import Foundation
import UserNotifications

/// Works out *when* to nudge Nines about something (pure, unit-tested).
enum ReminderPlanner {
    struct Reminder: Equatable, Sendable {
        var fireAt: Date
        var title: String
        var body: String
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = NoteDate.timeZone
        return c
    }

    /// Quiet hours: nothing between 23:30 and 07:30. Earlier → 22:30 the same night,
    /// later → 07:30 the next morning.
    static func respectQuietHours(_ date: Date) -> Date {
        let c = calendar
        let h = c.component(.hour, from: date), m = c.component(.minute, from: date)
        let minutes = h * 60 + m
        if minutes >= 23 * 60 + 30 {
            return c.date(bySettingHour: 22, minute: 30, second: 0, of: date) ?? date
        }
        if minutes < 7 * 60 + 30 {
            return c.date(bySettingHour: 7, minute: 30, second: 0, of: date) ?? date
        }
        return date
    }

    /// The deadline ladder (7d, 3d, 1d, morning-of, 3h before) or a single nudge for
    /// tasks/events. Only future reminders are returned, never after a deadline, moved
    /// out of quiet hours and de-duplicated.
    static func plan(kind: CaptureKind, title: String, due: Date, hasTime: Bool, now: Date = Date()) -> [Reminder] {
        let c = calendar
        // All-day deadlines are due at 23:59; all-day tasks/events get a 9:00 nudge.
        let effectiveDue: Date = hasTime ? due : (c.date(bySettingHour: kind == .deadline ? 23 : 9, minute: kind == .deadline ? 59 : 0, second: 0, of: due) ?? due)
        let dueText = describe(effectiveDue, hasTime: hasTime, now: now)
        var out: [Reminder] = []

        switch kind {
        case .deadline:
            let ladder: [(Int, String)] = [(7, "A week till"), (3, "3 days till"), (1, "Tomorrow:")]
            for (days, prefix) in ladder {
                guard let day = c.date(byAdding: .day, value: -days, to: effectiveDue),
                      let at = c.date(bySettingHour: 20, minute: 0, second: 0, of: day) else { continue }
                out.append(Reminder(fireAt: at, title: "\(prefix) \(title)", body: line(days: days, due: dueText)))
            }
            if let morning = c.date(bySettingHour: 8, minute: 0, second: 0, of: effectiveDue) {
                out.append(Reminder(fireAt: morning, title: "Today: \(title)", body: "Due \(dueText). You got this lah."))
            }
            if hasTime, let late = c.date(byAdding: .hour, value: -3, to: effectiveDue) {
                out.append(Reminder(fireAt: late, title: "3 hours left: \(title)", body: "Due \(dueText). Final push 💪"))
            }
        case .event:
            let before = c.date(byAdding: .minute, value: hasTime ? -30 : 0, to: effectiveDue) ?? effectiveDue
            out.append(Reminder(fireAt: before, title: title, body: hasTime ? "In 30 minutes (\(dueText))." : "Today."))
        default:
            out.append(Reminder(fireAt: effectiveDue, title: title, body: "You asked me to remind you. Here I am 👋"))
        }

        // Quiet hours, future only, sorted, de-duplicated.
        var seen = Set<Date>()
        return out
            .map { Reminder(fireAt: respectQuietHours($0.fireAt), title: $0.title, body: $0.body) }
            .filter { $0.fireAt > now.addingTimeInterval(60) && (kind != .deadline || $0.fireAt <= effectiveDue) }
            .sorted { $0.fireAt < $1.fireAt }
            .filter { seen.insert($0.fireAt).inserted }
    }

    private static func line(days: Int, due: String) -> String {
        switch days {
        case 7: "Due \(due). Plenty of time — which is exactly when it's easiest to start."
        case 3: "Due \(due). Maybe knock out the first bit tonight?"
        default: "Due \(due). Tonight's the night, boss."
        }
    }

    static func describe(_ date: Date, hasTime: Bool, now: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_MY")
        f.timeZone = NoteDate.timeZone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        f.dateFormat = days < 7 && days >= 0 ? "EEEE" : "EEE d MMM"
        var s = days == 0 ? "today" : (days == 1 ? "tomorrow" : f.string(from: date))
        if hasTime {
            f.dateFormat = "h:mm a"
            s += " \(f.string(from: date))"
        }
        return s
    }
}

/// Schedules local notifications for vault items. IDs are `item.<ninth_id>.<n>`, so an
/// item's reminders can be replaced or cancelled when it changes or is done.
enum ReminderScheduler {
    static func schedule(id: String, reminders: [ReminderPlanner.Reminder]) async {
        let center = UNUserNotificationCenter.current()
        await cancel(id: id)
        for (i, r) in reminders.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            content.threadIdentifier = id
            content.userInfo = ["ninth_id": id]
            let comps = ReminderPlanner.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: r.fireAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: "item.\(id).\(i)", content: content, trigger: trigger))
            } catch {
                Log.error("Couldn't schedule reminder: \(error.localizedDescription)", category: "notify")
            }
        }
        if !reminders.isEmpty {
            Log.info("Scheduled \(reminders.count) reminder(s) for \(id)", category: "notify")
        }
    }

    static func cancel(id: String) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map(\.identifier).filter { $0.hasPrefix("item.\(id).") }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Asks once; returns whether alerts are allowed.
    static func ensurePermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }
}
