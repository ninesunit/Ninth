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

    static let identifier = "briefing.next"

    /// Schedules the next 8:00 briefing (replacing any pending one).
    static func scheduleNext(input: Input, at hour: Int = 8) async {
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
        comps.minute = 0
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        do {
            try await center.add(UNNotificationRequest(identifier: identifier, content: content,
                                                       trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            Log.info("Briefing scheduled for \(NoteDate.format(input.day, includeTime: false)) \(hour):00", category: "notify")
        } catch {
            Log.error("Briefing scheduling failed: \(error.localizedDescription)", category: "notify")
        }
    }

    /// Today if it's before the briefing hour, otherwise tomorrow.
    static func nextBriefingDay(now: Date = Date(), hour: Int = 8) -> Date {
        let cal = ReminderPlanner.calendar
        let today = cal.startOfDay(for: now)
        return cal.component(.hour, from: now) < hour ? today : (cal.date(byAdding: .day, value: 1, to: today) ?? today)
    }
}
