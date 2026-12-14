import Foundation
import Observation
import GRDB

/// Daily recap, weekly review, On this day, pattern insights (CLAUDE.md §7.3).
@MainActor
@Observable
final class JournalService {
    private(set) var onThisDay: [OnThisDay] = []
    private(set) var insights: [Insight] = []

    struct OnThisDay: Identifiable, Hashable { var label: String; var note: NoteRecord; var id: String { label + note.path } }

    private let db: AppDatabase
    private let vault: VaultStore
    private let models: ModelManager

    init(db: AppDatabase, vault: VaultStore, models: ModelManager) {
        self.db = db
        self.vault = vault
        self.models = models
    }

    // MARK: Facts

    struct DayFacts: Sendable {
        var day: String
        var captures: [String]
        var done: [String]
        var xp: Int
        var steps: Int?
        var sleep: Double?
        var workouts: [String]
        var spent: Double
        var focusMinutes: Double
    }

    func facts(for date: Date) async -> DayFacts {
        let cal = ReminderPlanner.calendar
        let start = cal.startOfDay(for: date), end = start.addingTimeInterval(86_400)
        let key = NoteDate.format(date, includeTime: false)
        return (try? await db.reader.read { db in
            let caps = try NoteRecord.filter(Column("created") >= start && Column("created") < end && Column("type") != "journal")
                .fetchAll(db).map { "\($0.type ?? "note"): \($0.title)" }
            let done = try NoteRecord.filter(Column("status") == "done" && Column("modified") >= start.timeIntervalSince1970 && Column("modified") < end.timeIntervalSince1970)
                .fetchAll(db).map(\.title)
            let xp = try Int.fetchOne(db, sql: "SELECT COALESCE(SUM(amount),0) FROM xpEvent WHERE date >= ? AND date < ?", arguments: [start, end]) ?? 0
            let h = try HealthDay.fetchOne(db, key: key)
            let w = try WorkoutRecord.filter(Column("start") >= start && Column("start") < end).fetchAll(db).map { "\($0.kind) \(Int($0.minutes)) min" }
            let spent = try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(amount),0) FROM spend WHERE date >= ? AND date < ?", arguments: [start, end]) ?? 0
            let focus = try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(minutes),0) FROM focusSession WHERE start >= ? AND start < ?", arguments: [start, end]) ?? 0
            return DayFacts(day: key, captures: caps, done: done, xp: xp, steps: h?.steps, sleep: h?.sleepHours, workouts: w, spent: spent, focusMinutes: focus)
        }) ?? DayFacts(day: key, captures: [], done: [], xp: 0, steps: nil, sleep: nil, workouts: [], spent: 0, focusMinutes: 0)
    }

    // MARK: Daily recap (appended to Journal/YYYY-MM-DD.md once per day, after 21:00)

    func writeDailyRecapIfDue(now: Date = Date()) async {
        let hour = ReminderPlanner.calendar.component(.hour, from: now)
        let key = "journal.recap.\(NoteDate.format(now, includeTime: false))"
        guard hour >= 21, !UserDefaults.standard.bool(forKey: key) else { return }
        let f = await facts(for: now)
        var text = JournalService.templateRecap(f)
        if models.loadedInfo != nil, let ai = await models.complete([
            ChatMessage(role: .system, content: await PromptLibrary.load("recap", vault: vault.io)),
            ChatMessage(role: .user, content: JournalService.factsText(f))], maxTokens: 180, temperature: 0.7) {
            text = ai.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        do {
            try await vault.io.append("\n## Ninth's recap\n\(text)\n", to: "Journal/\(f.day).md",
                                      header: "---\ntype: journal\ndate: \(f.day)\n---\n# \(f.day)\n")
            UserDefaults.standard.set(true, forKey: key)
            Log.info("Daily recap written", category: "journal")
        } catch {
            Log.error("Recap failed: \(error)", category: "journal")
        }
    }

    nonisolated static func factsText(_ f: DayFacts) -> String {
        var lines = ["Date: \(f.day)"]
        if !f.captures.isEmpty { lines.append("Captured: " + f.captures.prefix(10).joined(separator: "; ")) }
        if !f.done.isEmpty { lines.append("Finished: " + f.done.joined(separator: "; ")) }
        if !f.workouts.isEmpty { lines.append("Moved: " + f.workouts.joined(separator: ", ")) }
        if let s = f.steps { lines.append("Steps: \(s)") }
        if let s = f.sleep { lines.append(String(format: "Slept: %.1f h", s)) }
        if f.focusMinutes > 0 { lines.append("Focus: \(Int(f.focusMinutes)) min") }
        if f.spent > 0 { lines.append("Spent: RM\(MoneyMath.format(f.spent))") }
        lines.append("XP earned: \(f.xp)")
        return lines.joined(separator: "\n")
    }

    nonisolated static func templateRecap(_ f: DayFacts) -> String {
        var parts: [String] = []
        if f.captures.isEmpty && f.done.isEmpty && f.workouts.isEmpty {
            parts.append("Quiet day. That's allowed.")
        } else {
            if !f.done.isEmpty { parts.append("You finished \(f.done.count == 1 ? f.done[0] : "\(f.done.count) things") — nice.") }
            if !f.workouts.isEmpty { parts.append("You moved: \(f.workouts.joined(separator: ", ")).") }
            else if let s = f.steps, s > 0 { parts.append("\(s) steps today.") }
            if !f.captures.isEmpty { parts.append("You told me \(f.captures.count) thing\(f.captures.count == 1 ? "" : "s").") }
            if f.focusMinutes >= 25 { parts.append("\(Int(f.focusMinutes)) minutes of focus. Respect.") }
        }
        parts.append("+\(f.xp) XP today.")
        return parts.joined(separator: " ")
    }

    // MARK: Weekly review (Sunday night → Journal/Weekly/YYYY-Www.md)

    func writeWeeklyReviewIfDue(now: Date = Date()) async -> String? {
        let cal = ReminderPlanner.calendar
        guard cal.component(.weekday, from: now) == 1, cal.component(.hour, from: now) >= 19 else { return nil }
        let week = MoneyMath.weekInterval(now)
        var iso = Calendar(identifier: .iso8601); iso.timeZone = NoteDate.timeZone
        let c = iso.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        let name = String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
        let path = "Journal/Weekly/\(name).md"
        if await vault.io.exists(path) { return nil }
        var days: [DayFacts] = []
        var d = week.start
        while d < week.end { days.append(await facts(for: d)); d = d.addingTimeInterval(86_400) }
        let text = JournalService.weeklyReview(name: name, days: days)
        try? await vault.io.writeText(text, to: path)
        Log.info("Weekly review written: \(name)", category: "journal")
        return text
    }

    nonisolated static func weeklyReview(name: String, days: [DayFacts]) -> String {
        let done = days.flatMap(\.done)
        let workouts = days.flatMap(\.workouts)
        let xp = days.reduce(0) { $0 + $1.xp }
        let spent = days.reduce(0) { $0 + $1.spent }
        let steps = days.compactMap(\.steps)
        let focus = days.reduce(0) { $0 + $1.focusMinutes }
        let best = days.max { $0.xp < $1.xp }
        var out = "---\ntype: weekly_review\nweek: \(name)\n---\n# Week \(name)\n\n"
        out += "## Done\n" + (done.isEmpty ? "- (nothing ticked off — next week!)\n" : done.map { "- \($0)\n" }.joined()) + "\n"
        out += "## Body\n- \(workouts.count) workout\(workouts.count == 1 ? "" : "s")"
        if !steps.isEmpty { out += ", avg \(steps.reduce(0, +) / steps.count) steps/day" }
        out += "\n\n## Focus\n- \(Int(focus)) minutes\n\n## Money\n- RM\(MoneyMath.format(spent)) spent\n\n"
        out += "## Highlights\n- \(xp) XP earned"
        if let best, best.xp > 0 { out += "\n- Best day: \(best.day) (\(best.xp) XP)" }
        out += "\n\n## A question for next week\n\(questions[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % questions.count])\n"
        return out
    }

    nonisolated static let questions = [
        "What's one thing you want future-you to thank you for by next Sunday?",
        "Which deadline would feel amazing to finish early?",
        "When's your jog this week? Pick a day now.",
        "What song are you going to finish (or start)?",
        "Who do you want to spend more time with this week?",
    ]

    // MARK: On this day

    func refreshOnThisDay(now: Date = Date()) async {
        let cal = ReminderPlanner.calendar
        let targets: [(String, Date)] = [
            ("A week ago", cal.date(byAdding: .day, value: -7, to: now)!),
            ("A month ago", cal.date(byAdding: .month, value: -1, to: now)!),
            ("A trimester ago", cal.date(byAdding: .month, value: -4, to: now)!),
            ("A year ago", cal.date(byAdding: .year, value: -1, to: now)!),
        ]
        var out: [OnThisDay] = []
        for (label, date) in targets {
            let start = cal.startOfDay(for: date), end = start.addingTimeInterval(86_400)
            if let note = try? await db.reader.read({ db in
                try NoteRecord.filter(Column("created") >= start && Column("created") < end).order(Column("created")).fetchOne(db)
            }) {
                out.append(OnThisDay(label: label, note: note))
            }
        }
        onThisDay = out
    }

    // MARK: Pattern insights (data-science corner)

    struct Insight: Identifiable, Hashable {
        var id: String
        var title: String
        var detail: String
        var symbol: String
        var points: [Double] = []
    }

    func refreshInsights() async {
        let data: ([HealthDay], [WorkoutRecord], [XPEvent], [FocusSession], [Spend], [InsightState]) = (try? await db.reader.read { db in
            (try HealthDay.fetchAll(db), try WorkoutRecord.fetchAll(db),
             try XPEvent.filter(Column("date") >= Date().addingTimeInterval(-90 * 86_400)).fetchAll(db),
             try FocusSession.fetchAll(db), try Spend.fetchAll(db), try InsightState.fetchAll(db))
        }) ?? ([], [], [], [], [], [])
        let dismissed = Set(data.5.filter(\.dismissed).map(\.id))
        let pinned = Set(data.5.filter(\.pinned).map(\.id))
        insights = InsightMath.all(days: data.0, workouts: data.1, xp: data.2, focus: data.3, spends: data.4)
            .filter { !dismissed.contains($0.id) }
            .sorted { pinned.contains($0.id) && !pinned.contains($1.id) }
    }

    func setInsight(_ id: String, pinned: Bool? = nil, dismissed: Bool? = nil) async {
        _ = try? await db.writer.write { db in
            var s = try InsightState.fetchOne(db, key: id) ?? InsightState(id: id, pinned: false, dismissed: false)
            if let pinned { s.pinned = pinned }
            if let dismissed { s.dismissed = dismissed }
            try s.save(db)
        }
        await refreshInsights()
    }
}

/// Correlations from Nines' own history (pure, tested). Only shown with enough data.
enum InsightMath {
    static func all(days: [HealthDay], workouts: [WorkoutRecord], xp: [XPEvent], focus: [FocusSession], spends: [Spend]) -> [JournalService.Insight] {
        var out: [JournalService.Insight] = []
        if let i = sleepVsWorkout(days: days, workouts: workouts) { out.append(i) }
        if let i = bestWeekday(xp: xp) { out.append(i) }
        if let i = focusTime(focus) { out.append(i) }
        if let i = spendingDay(spends) { out.append(i) }
        if let i = stepsTrend(days) { out.append(i) }
        return out
    }

    static func sleepVsWorkout(days: [HealthDay], workouts: [WorkoutRecord]) -> JournalService.Insight? {
        let workoutDays = Set(workouts.map { NoteDate.format($0.start, includeTime: false) })
        let withSleep = days.filter { $0.sleepHours != nil }
        let a = withSleep.filter { workoutDays.contains($0.day) }.compactMap(\.sleepHours)
        let b = withSleep.filter { !workoutDays.contains($0.day) }.compactMap(\.sleepHours)
        guard a.count >= 4, b.count >= 4, let ma = BodyMath.average(a), let mb = BodyMath.average(b), abs(ma - mb) >= 0.3 else { return nil }
        return .init(id: "sleep-workout", title: ma > mb ? "You sleep longer on days you train" : "You sleep less on training days",
                     detail: String(format: "%.1fh on workout days vs %.1fh otherwise.", ma, mb), symbol: "bed.double", points: [mb, ma])
    }

    static func bestWeekday(xp: [XPEvent]) -> JournalService.Insight? {
        guard xp.count >= 20 else { return nil }
        let cal = ReminderPlanner.calendar
        var totals = [Int](repeating: 0, count: 8)
        for e in xp { totals[cal.component(.weekday, from: e.date)] += e.amount }
        guard let best = (1...7).max(by: { totals[$0] < totals[$1] }), totals[best] > 0 else { return nil }
        let names = ["", "Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"]
        return .init(id: "best-weekday", title: "\(names[best]) are your power days",
                     detail: "Most of your XP lands on \(names[best]). Plan the hard stuff there.", symbol: "bolt",
                     points: (1...7).map { Double(totals[$0]) })
    }

    static func focusTime(_ sessions: [FocusSession]) -> JournalService.Insight? {
        guard sessions.count >= 5 else { return nil }
        let cal = ReminderPlanner.calendar
        let byHour = Dictionary(grouping: sessions) { cal.component(.hour, from: $0.start) }.mapValues { $0.reduce(0) { $0 + $1.minutes } }
        guard let best = byHour.max(by: { $0.value < $1.value }) else { return nil }
        return .init(id: "focus-hour", title: "You focus best around \(best.key):00",
                     detail: "\(Int(best.value)) focus minutes started in that hour.", symbol: "brain.head.profile")
    }

    static func spendingDay(_ spends: [Spend]) -> JournalService.Insight? {
        guard spends.count >= 15 else { return nil }
        let cal = ReminderPlanner.calendar
        let byDay = Dictionary(grouping: spends) { cal.component(.weekday, from: $0.date) }.mapValues { $0.reduce(0) { $0 + $1.amount } }
        guard let top = byDay.max(by: { $0.value < $1.value }) else { return nil }
        let names = ["", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        return .init(id: "spend-day", title: "\(names[top.key]) is your spendiest day",
                     detail: "RM\(MoneyMath.format(top.value)) in total on \(names[top.key])s so far.", symbol: "creditcard")
    }

    static func stepsTrend(_ days: [HealthDay]) -> JournalService.Insight? {
        let sorted = days.filter { $0.steps != nil }.sorted { $0.day < $1.day }
        guard sorted.count >= 14 else { return nil }
        let recent = sorted.suffix(7).compactMap(\.steps), before = sorted.dropLast(7).suffix(7).compactMap(\.steps)
        guard let r = BodyMath.average(recent.map(Double.init)), let b = BodyMath.average(before.map(Double.init)), b > 0 else { return nil }
        let change = (r - b) / b
        guard abs(change) >= 0.15 else { return nil }
        return .init(id: "steps-trend", title: change > 0 ? "You're moving more this week" : "Fewer steps this week",
                     detail: change > 0 ? "Up \(Int(change * 100))% on last week. Keep it rolling." : "Down \(Int(-change * 100))% — a short walk today would be a win.",
                     symbol: "figure.walk", points: sorted.suffix(14).compactMap { $0.steps.map(Double.init) })
    }
}
