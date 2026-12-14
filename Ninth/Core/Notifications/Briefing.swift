import Foundation
import UserNotifications

/// The morning briefing (CLAUDE.md §7.1). Phase 1 writes it with templates from the
/// calendar + vault; Phase 3 lets the local model rewrite it in Ninth's voice.
enum Briefing {
    struct Input: Sendable {
        var day: Date
        var events: [(title: String, start: Date, location: String?)]
        var due: [(title: String, due: Date, kind: CaptureKind)]
        var creatureName: String?
    }

    static let missions = [
        "Tiny mission: 10-minute walk after lunch. That's it.",
        "Tiny mission: put your shoes on and step outside for 5 minutes.",
        "Tiny mission: drink a full bottle of water before 2pm.",
        "Tiny mission: stretch for 3 minutes before bed.",
        "Tiny mission: take the stairs once today.",
        "Tiny mission: 20 squats while your code compiles.",
        "Tiny mission: play guitar for 10 minutes, no pressure.",
    ]

    static func compose(_ input: Input) -> (title: String, body: String) {
        let cal = ReminderPlanner.calendar
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_MY")
        f.timeZone = NoteDate.timeZone
        f.dateFormat = "h:mm a"

        let weekday = cal.component(.weekday, from: input.day)
        let title: String = switch weekday {
        case 1: "Sunday, Nines ☀️"
        case 2: "Monday. Let's ease in."
        case 6: "Friday! Almost there."
        case 7: "Saturday 🎉"
        default: "Morning, Nines ☀️"
        }

        var lines: [String] = []
        let todays = input.events.filter { cal.isDate($0.start, inSameDayAs: input.day) }.sorted { $0.start < $1.start }
        if todays.isEmpty {
            lines.append("Nothing on the calendar today.")
        } else {
            let first = todays[0]
            let where_ = first.location.map { " (\($0))" } ?? ""
            lines.append(todays.count == 1
                ? "1 thing today: \(first.title) at \(f.string(from: first.start))\(where_)."
                : "\(todays.count) things today, first is \(first.title) at \(f.string(from: first.start))\(where_).")
        }

        let horizon = cal.date(byAdding: .day, value: 3, to: cal.startOfDay(for: input.day)) ?? input.day
        let soon = input.due.filter { $0.due <= horizon }.sorted { $0.due < $1.due }
        if let next = soon.first {
            let when = ReminderPlanner.describe(next.due, hasTime: false, now: input.day)
            lines.append(soon.count == 1 ? "Due soon: \(next.title) (\(when))." : "\(soon.count) due soon — first: \(next.title) (\(when)).")
        }

        let dayIndex = cal.ordinality(of: .day, in: .era, for: input.day) ?? 0
        lines.append(missions[dayIndex % missions.count])
        return (title, lines.joined(separator: " "))
    }

    // MARK: Night / tomorrow briefing

    /// Evening heads-up about tomorrow: first class + room, what's due soon, what to pack,
    /// and a bedtime nudge when tomorrow starts early.
    static func composeTomorrow(_ input: Input) -> (title: String, body: String) {
        let cal = ReminderPlanner.calendar
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_MY")
        f.timeZone = NoteDate.timeZone
        f.dateFormat = "h:mm a"
        let tomorrow = input.events.filter { cal.isDate($0.start, inSameDayAs: input.day) }.sorted { $0.start < $1.start }
        var lines: [String] = []
        if let first = tomorrow.first {
            let room = first.location.map { " in \($0)" } ?? ""
            lines.append(tomorrow.count == 1
                ? "Tomorrow: \(first.title) at \(f.string(from: first.start))\(room)."
                : "Tomorrow: \(tomorrow.count) things, first \(first.title) at \(f.string(from: first.start))\(room).")
            let hour = cal.component(.hour, from: first.start)
            if hour < 10 { lines.append("Early start — try to sleep by midnight.") }
        } else {
            lines.append("Nothing on the calendar tomorrow. Free day energy.")
        }
        let horizon = cal.date(byAdding: .day, value: 3, to: cal.startOfDay(for: input.day)) ?? input.day
        let due = input.due.filter { $0.due <= horizon }.sorted { $0.due < $1.due }
        if !due.isEmpty {
            lines.append("Due soon: " + due.prefix(3).map { "\($0.title) (\(ReminderPlanner.describe($0.due, hasTime: false, now: input.day)))" }.joined(separator: ", ") + ".")
        }
        let pack = packingList(for: tomorrow.map(\.title))
        if !pack.isEmpty { lines.append("Pack: " + pack.joined(separator: ", ") + ".") }
        return ("Tomorrow 🌙", lines.joined(separator: " "))
    }

    static func packingList(for titles: [String]) -> [String] {
        guard !titles.isEmpty else { return [] }
        let t = titles.joined(separator: " ").lowercased()
        var items = ["laptop", "charger"]
        if t.contains("lab") { items.append("lab coat") }
        if t.contains("exam") || t.contains("test") || t.contains("quiz") { items.append("student ID + pens") }
        if t.contains("gym") || t.contains("futsal") || t.contains("badminton") { items.append("gym clothes") }
        return items
    }

    static let nightIdentifier = "briefing.night"

    /// Schedules tonight's (or tomorrow night's) "tomorrow" briefing.
    static func scheduleNight(input: Input, hour: Int, minute: Int) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let (title, body) = composeTomorrow(input)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let cal = ReminderPlanner.calendar
        let tonight = cal.date(byAdding: .day, value: -1, to: input.day) ?? input.day
        var comps = cal.dateComponents([.year, .month, .day], from: tonight)
        comps.hour = hour
        comps.minute = minute
        center.removePendingNotificationRequests(withIdentifiers: [nightIdentifier])
        try? await center.add(UNNotificationRequest(identifier: nightIdentifier, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }

    /// The day the next night briefing talks about: tomorrow if it's before the night time today,
    /// else the day after tomorrow.
    static func nextNightTarget(now: Date = Date(), hour: Int, minute: Int) -> Date {
        let cal = ReminderPlanner.calendar
        let today = cal.startOfDay(for: now)
        let mins = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let offset = mins < hour * 60 + minute ? 1 : 2
        return cal.date(byAdding: .day, value: offset, to: today) ?? today
    }

    static let identifier = "briefing.next"

    /// Schedules the next morning briefing (replacing any pending one).
    static func scheduleNext(input: Input, at hour: Int = 8, minute: Int = 0) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let (title, body) = compose(input)
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var comps = ReminderPlanner.calendar.dateComponents([.year, .month, .day], from: input.day)
        comps.hour = hour
        comps.minute = minute
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        do {
            try await center.add(UNNotificationRequest(identifier: identifier, content: content,
                                                       trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            Log.info("Briefing scheduled for \(NoteDate.format(input.day, includeTime: false)) \(hour):\(String(format: "%02d", minute))", category: "notify")
        } catch {
            Log.error("Briefing scheduling failed: \(error.localizedDescription)", category: "notify")
        }
    }

    /// Today if it's before the briefing hour, otherwise tomorrow.
    static func nextBriefingDay(now: Date = Date(), hour: Int = 8, minute: Int = 0) -> Date {
        let cal = ReminderPlanner.calendar
        let today = cal.startOfDay(for: now)
        let mins = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        return mins < hour * 60 + minute ? today : (cal.date(byAdding: .day, value: 1, to: today) ?? today)
    }
}
