import Foundation
import Observation
import GRDB
import UIKit
import UserNotifications

/// Gym tracking (Lyfta/Hevy-style), automated: Ninth picks today's routine from your program,
/// pre-fills every set from last time with a progressive-overload nudge, starts the rest timer
/// when you tick a set, spots PRs, and saves to Health + the vault when you finish.
@MainActor
@Observable
final class GymStore {
    struct ActiveSet: Codable, Hashable, Identifiable {
        var id = UUID()
        var weight: Double
        var reps: Int
        var done = false
        var isWarmup = false
        var prs: [String] = []
        var previous: String?
    }

    struct ActiveExercise: Codable, Hashable, Identifiable {
        var id = UUID()
        var exerciseID: String
        var sets: [ActiveSet]
        var restSeconds: Int
        var targetReps: Int
        var note: String?
    }

    struct Active: Codable, Hashable {
        var name: String
        var start: Date
        var routineID: Int64?
        var exercises: [ActiveExercise]
    }

    private(set) var library: [Exercise] = Exercise.load()
    private(set) var routines: [RoutineRecord] = []
    private(set) var sessions: [GymSession] = []
    private(set) var lastPRs: [String] = []
    var active: Active? { didSet { persistActive() } }
    private(set) var restEndsAt: Date?

    let db: AppDatabase
    private let vault: VaultStore
    private let creature: CreatureStore
    private let rules: RuleEngine
    private let flags: FeatureFlags
    private var historyCache: [String: [TrainMath.SetResult]] = [:]

    init(db: AppDatabase, vault: VaultStore, creature: CreatureStore, rules: RuleEngine, flags: FeatureFlags) {
        self.db = db
        self.vault = vault
        self.creature = creature
        self.rules = rules
        self.flags = flags
        if let d = UserDefaults.standard.data(forKey: "gym.active") { active = try? JSONDecoder().decode(Active.self, from: d) }
    }

    func exercise(_ id: String) -> Exercise? { library.first { $0.id == id } }

    var program: TrainMath.Program? {
        get { UserDefaults.standard.string(forKey: "gym.program").flatMap(TrainMath.Program.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: "gym.program") }
    }

    func reload() async {
        do {
            let (r, s, custom) = try await db.reader.read { db in
                (try RoutineRecord.order(Column("position")).fetchAll(db),
                 try GymSession.order(Column("start").desc).limit(200).fetchAll(db),
                 try Data.fetchAll(db, sql: "SELECT json FROM customExercise"))
            }
            routines = r
            sessions = s
            let extra = custom.compactMap { try? JSONDecoder().decode(Exercise.self, from: $0) }
            library = Exercise.load() + extra.filter { e in !Exercise.load().contains { $0.id == e.id } }
            if routines.isEmpty { await setProgram(program ?? .ppl) }
        } catch {
            Log.error("Gym reload failed: \(error)", category: "train")
        }
    }

    /// Replaces the routines with an auto-generated program.
    func setProgram(_ p: TrainMath.Program) async {
        program = p
        let items = TrainMath.routines(for: p)
        _ = try? await db.writer.write { db in
            try RoutineRecord.filter(Column("program") != nil).deleteAll(db)
            for (i, r) in items.enumerated() {
                var rec = RoutineRecord(name: r.name, program: p.rawValue, position: i, items: (try? JSONEncoder().encode(r.items)) ?? Data())
                try rec.insert(db)
            }
        }
        routines = (try? await db.reader.read { try RoutineRecord.order(Column("position")).fetchAll($0) }) ?? []
        Log.info("Program set: \(p.rawValue)", category: "train")
    }

    /// Today's routine: next in rotation after the last session.
    var todaysRoutine: RoutineRecord? {
        let names = routines.map(\.name)
        let next = TrainMath.nextRoutine(names: names, lastDone: sessions.first(where: { names.contains($0.name) })?.name)
        return routines.first { $0.name == next }
    }

    var daysSinceLastSession: Int? {
        sessions.first.map { Int(Date().timeIntervalSince($0.start) / 86_400) }
    }

    // MARK: Workout

    func start(_ routine: RoutineRecord?) async {
        var exercises: [ActiveExercise] = []
        for item in routine?.decoded ?? [] {
            exercises.append(await prefilled(item.exerciseID, sets: item.sets, reps: item.reps, rest: item.restSeconds))
        }
        active = Active(name: routine?.name ?? "Workout", start: Date(), routineID: routine?.id, exercises: exercises)
        SoundFX.shared.play(.open)
        Log.info("Workout started: \(active?.name ?? "")", category: "train")
    }

    func addExercise(_ id: String) async {
        guard active != nil else { return }
        active?.exercises.append(await prefilled(id, sets: 3, reps: 10, rest: 90))
    }

    func addSet(to exerciseIndex: Int) {
        guard var ex = active?.exercises[exerciseIndex] else { return }
        let last = ex.sets.last
        ex.sets.append(ActiveSet(weight: last?.weight ?? 0, reps: last?.reps ?? ex.targetReps))
        active?.exercises[exerciseIndex] = ex
    }

    func removeExercise(at i: Int) { active?.exercises.remove(at: i) }

    /// Ticking a set: PR check, rest timer, sounds.
    func toggle(_ exerciseIndex: Int, _ setIndex: Int) async {
        guard var ex = active?.exercises[exerciseIndex], setIndex < ex.sets.count else { return }
        var set = ex.sets[setIndex]
        set.done.toggle()
        if set.done {
            let history = await history(for: ex.exerciseID)
            let bodyweight = !(exercise(ex.exerciseID)?.usesWeight ?? true)
            set.prs = set.isWarmup ? [] : TrainMath.prs(for: .init(weight: set.weight, reps: set.reps), history: history, bodyweight: bodyweight).map(\.rawValue)
            if set.prs.isEmpty { SoundFX.shared.play(.coin) } else { SoundFX.shared.play(.levelUp); UINotificationFeedbackGenerator().notificationOccurred(.success) }
            startRest(ex.restSeconds)
        } else {
            set.prs = []
        }
        ex.sets[setIndex] = set
        active?.exercises[exerciseIndex] = ex
    }

    func startRest(_ seconds: Int) {
        guard seconds > 0 else { return }
        let end = Date().addingTimeInterval(Double(seconds))
        restEndsAt = end
        LiveActivities.start(kind: .rest, title: "Rest", subtitle: active?.name ?? "", start: Date(), end: end,
                             sprite: creature.spriteCode, accent: 0x74C77F, enabled: flags.isOn(.liveActivities))
        let content = UNMutableNotificationContent()
        content.title = "Rest's over 💪"
        content.body = "Next set."
        content.sound = .default
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["gym.rest"])
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "gym.rest", content: content,
                                                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(seconds), repeats: false)))
    }

    func skipRest() {
        restEndsAt = nil
        LiveActivities.end(kind: .rest)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["gym.rest"])
    }

    func discard() {
        skipRest()
        active = nil
    }

    /// Saves everything; returns a short summary.
    func finish() async -> String? {
        guard let a = active else { return nil }
        skipRest()
        let end = Date()
        let done = a.exercises.flatMap { ex in ex.sets.enumerated().filter { $0.element.done }.map { (ex, $0.offset, $0.element) } }
        guard !done.isEmpty else { active = nil; return nil }
        let volume = done.reduce(0.0) { $0 + $1.2.weight * Double($1.2.reps) }
        let prCount = done.filter { !$0.2.prs.isEmpty }.count
        let session = GymSession(name: a.name, start: a.start, end: end, routineID: a.routineID, volume: volume)
        let sets = done.map { (ex, idx, s) in
            GymSet(sessionID: 0, exerciseID: ex.exerciseID, idx: idx, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, isPR: !s.prs.isEmpty, at: end)
        }
        let sid: Int64? = try? await db.writer.write { db in
            var s = session
            try s.insert(db)
            for var set in sets { set.sessionID = s.id!; try set.insert(db) }
            return s.id
        }
        active = nil
        historyCache = [:]
        lastPRs = done.flatMap { d in d.2.prs.map { "\(self.exercise(d.0.exerciseID)?.name ?? d.0.exerciseID): \($0)" } }
        let minutes = Int(end.timeIntervalSince(a.start) / 60)
        creature.award([.body: min(60, 15 + done.count * 2 + prCount * 5), .bond: 1], reason: "gym \(a.name)")
        await rules.handle(.workout)
        await writeNote(a, end: end, volume: volume)
        if UserDefaults.standard.object(forKey: "gym.saveToHealth") as? Bool ?? true, let sid {
            if await HealthWriter.saveStrength(start: a.start, end: end) {
                _ = try? await db.writer.write { db in try db.execute(sql: "UPDATE gymSession SET healthSaved = 1 WHERE id = ?", arguments: [sid]) }
            }
        }
        await reload()
        SoundFX.shared.play(.questDone)
        return "\(a.name): \(minutes) min, \(done.count) sets, \(Int(volume)) kg volume\(prCount > 0 ? ", \(prCount) PR\(prCount == 1 ? "" : "s") 🏆" : "")."
    }

    private func writeNote(_ a: Active, end: Date, volume: Double) async {
        var lines = ["| Exercise | Sets |", "|---|---|"]
        for ex in a.exercises {
            let done = ex.sets.filter(\.done)
            guard !done.isEmpty else { continue }
            let sets = done.map { s in (s.weight > 0 ? "\(MoneyMath.format(s.weight))×\(s.reps)" : "\(s.reps)") + (s.prs.isEmpty ? "" : " 🏆") }.joined(separator: ", ")
            lines.append("| \(exercise(ex.exerciseID)?.name ?? ex.exerciseID) | \(sets) |")
        }
        var note = MarkdownNote()
        note["type"] = "workout"
        note["kind"] = "strength"
        note["created"] = NoteDate.format(a.start, includeTime: true)
        note["minutes"] = "\(Int(end.timeIntervalSince(a.start) / 60))"
        note["volume_kg"] = "\(Int(volume))"
        note.body = "# \(a.name)\n\n" + lines.joined(separator: "\n") + "\n"
        _ = try? await vault.io.createNote(note, folder: "Body/Workouts", title: "\(NoteDate.format(a.start, includeTime: false)) \(a.name)")
    }

    // MARK: History + stats

    func history(for exerciseID: String) async -> [TrainMath.SetResult] {
        if let h = historyCache[exerciseID] { return h }
        let rows: [GymSet] = (try? await db.reader.read { db in
            try GymSet.filter(Column("exerciseID") == exerciseID && Column("isWarmup") == false).fetchAll(db)
        }) ?? []
        let h = rows.map { TrainMath.SetResult(weight: $0.weight, reps: $0.reps) }
        historyCache[exerciseID] = h
        return h
    }

    private func prefilled(_ exerciseID: String, sets: Int, reps: Int, rest: Int) async -> ActiveExercise {
        let last: [GymSet] = (try? await db.reader.read { db in
            guard let sid = try Int64.fetchOne(db, sql: "SELECT sessionID FROM gymSet WHERE exerciseID = ? AND isWarmup = 0 ORDER BY at DESC LIMIT 1", arguments: [exerciseID]) else { return [] }
            return try GymSet.filter(Column("sessionID") == sid && Column("exerciseID") == exerciseID && Column("isWarmup") == false).order(Column("idx")).fetchAll(db)
        }) ?? []
        let ex = exercise(exerciseID)
        let suggestion = TrainMath.suggestion(last: last.map { .init(weight: $0.weight, reps: $0.reps) }, targetReps: reps, equipment: ex?.equipment ?? "")
        let count = max(sets, 1)
        let built = (0..<count).map { i -> ActiveSet in
            let prev = i < last.count ? last[i] : last.last
            return ActiveSet(weight: suggestion?.weight ?? prev?.weight ?? 0, reps: suggestion?.reps ?? reps,
                             previous: prev.map { ($0.weight > 0 ? "\(MoneyMath.format($0.weight))kg × " : "") + "\($0.reps)" })
        }
        let note: String? = suggestion.flatMap { s in
            guard let top = last.map(\.weight).max(), s.weight > top else { return nil }
            return "+\(MoneyMath.format(s.weight - top)) kg — you hit all reps last time"
        }
        return ActiveExercise(exerciseID: exerciseID, sets: built, restSeconds: rest, targetReps: reps, note: note)
    }

    /// Sets per muscle in the last 7 days (working sets only).
    func weeklySetsPerMuscle() async -> [(muscle: String, sets: Int)] {
        let since = Date().addingTimeInterval(-7 * 86_400)
        let rows: [GymSet] = (try? await db.reader.read { db in try GymSet.filter(Column("at") >= since && Column("isWarmup") == false).fetchAll(db) }) ?? []
        var counts: [String: Int] = [:]
        for r in rows { counts[exercise(r.exerciseID)?.muscle ?? "other", default: 0] += 1 }
        return counts.map { (muscle: $0.key, sets: $0.value) }.sorted { $0.sets > $1.sets }
    }

    /// Best estimated 1RM per exercise (top 12).
    func personalRecords() async -> [(exercise: String, e1rm: Double, best: String)] {
        let rows: [GymSet] = (try? await db.reader.read { db in try GymSet.filter(Column("isWarmup") == false && Column("weight") > 0).fetchAll(db) }) ?? []
        let grouped = Dictionary(grouping: rows, by: \.exerciseID)
        return grouped.compactMap { id, sets in
            guard let best = sets.max(by: { TrainMath.e1RM(weight: $0.weight, reps: $0.reps) < TrainMath.e1RM(weight: $1.weight, reps: $1.reps) }) else { return nil }
            return (exercise: exercise(id)?.name ?? id, e1rm: TrainMath.e1RM(weight: best.weight, reps: best.reps), best: "\(MoneyMath.format(best.weight))kg × \(best.reps)")
        }.sorted { $0.e1rm > $1.e1rm }.prefix(12).map { $0 }
    }

    /// e1RM per session for one exercise (for its progress chart).
    func progress(for exerciseID: String) async -> [(date: Date, e1rm: Double)] {
        let rows: [GymSet] = (try? await db.reader.read { db in try GymSet.filter(Column("exerciseID") == exerciseID && Column("isWarmup") == false).order(Column("at")).fetchAll(db) }) ?? []
        return Dictionary(grouping: rows, by: \.sessionID).compactMap { _, sets in
            sets.map { TrainMath.e1RM(weight: $0.weight, reps: $0.reps) }.max().map { (date: sets[0].at, e1rm: $0) }
        }.sorted { $0.date < $1.date }
    }

    func sets(for session: GymSession) async -> [GymSet] {
        guard let id = session.id else { return [] }
        return (try? await db.reader.read { db in try GymSet.filter(Column("sessionID") == id).order(Column("exerciseID"), Column("idx")).fetchAll(db) }) ?? []
    }

    // MARK: Import

    /// Imports a Hevy / Strong / Lyfta CSV export. Unknown exercises become custom ones.
    func importCSV(_ text: String) async -> String {
        let rows = TrainMath.parseWorkoutCSV(text)
        guard !rows.isEmpty else { return "Couldn't read that file. Export a CSV from Hevy, Strong or Lyfta and try again." }
        var custom: [Exercise] = []
        func resolve(_ name: String) -> String {
            if let m = TrainMath.match(name, in: library + custom) { return m.id }
            let e = Exercise(id: "custom-" + name.lowercased().filter { $0.isLetter || $0.isNumber }, name: name, muscle: "other", secondary: "", equipment: "other", kind: "weight")
            custom.append(e)
            return e.id
        }
        let grouped = Dictionary(grouping: rows) { "\($0.workout)|\($0.start.timeIntervalSince1970)" }
        let existingStarts = Set(sessions.map { Int($0.start.timeIntervalSince1970) })
        var imported = 0, setCount = 0
        var batches: [(GymSession, [GymSet])] = []
        for (_, group) in grouped {
            guard let first = group.first, !existingStarts.contains(Int(first.start.timeIntervalSince1970)) else { continue }
            let session = GymSession(name: first.workout, start: first.start, end: first.start.addingTimeInterval(3600),
                                     volume: group.reduce(0) { $0 + $1.weight * Double($1.reps) }, source: "import")
            var idxByExercise: [String: Int] = [:]
            let sets = group.map { r -> GymSet in
                let id = resolve(r.exercise)
                let idx = idxByExercise[id, default: 0]
                idxByExercise[id] = idx + 1
                return GymSet(sessionID: 0, exerciseID: id, idx: idx, weight: r.weight, reps: r.reps, isWarmup: r.isWarmup, at: r.start)
            }
            batches.append((session, sets))
            imported += 1
            setCount += sets.count
        }
        let customs = custom
        let toSave = batches
        _ = try? await db.writer.write { db in
            for e in customs { try db.execute(sql: "INSERT OR REPLACE INTO customExercise (id, json) VALUES (?, ?)", arguments: [e.id, try JSONEncoder().encode(e)]) }
            for (session, sets) in toSave {
                var s = session
                try s.insert(db)
                for var set in sets { set.sessionID = s.id!; try set.insert(db) }
            }
        }
        historyCache = [:]
        await reload()
        Log.notice("Imported \(imported) workouts, \(setCount) sets", category: "train")
        return "Imported \(imported) workout\(imported == 1 ? "" : "s") (\(setCount) sets)\(custom.isEmpty ? "" : ", \(custom.count) new exercise\(custom.count == 1 ? "" : "s")")."
    }

    private func persistActive() {
        if let active, let d = try? JSONEncoder().encode(active) { UserDefaults.standard.set(d, forKey: "gym.active") }
        else { UserDefaults.standard.removeObject(forKey: "gym.active") }
    }
}

extension GymStore {
    /// Working sets in the last `days` days, mapped to muscles (for recovery + the weekly body map).
    func recentWorkSets(days: Int = 7) async -> [MuscleMath.WorkSet] {
        let since = Date().addingTimeInterval(-Double(days) * 86_400)
        let rows: [GymSet] = (try? await db.reader.read { db in try GymSet.filter(Column("at") >= since && Column("isWarmup") == false).fetchAll(db) }) ?? []
        return rows.map { r in
            let t = MuscleMath.targets(exercise(r.exerciseID), guide: ExerciseGuide.all[r.exerciseID])
            return MuscleMath.WorkSet(at: r.at, primary: t.primary, secondary: t.secondary)
        }
    }

    /// Days with any training (gym sessions) in a range, for the calendar.
    func sessionDays(from: Date) -> Set<String> {
        Set(sessions.filter { $0.start >= from }.map { NoteDate.format($0.start, includeTime: false) })
    }
}
