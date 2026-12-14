import Foundation
import EventKit
import Observation
import UIKit

/// Reads the iPhone Calendar (which already has eBwise + Outlook + Google synced in).
///
/// - **Next up:** the next event today/tomorrow for the Now card and widget.
/// - **Ninth calendar bridge:** events on a calendar named "Ninth" (default) become
///   deadline notes in the vault with a reminder ladder. Anything that can write to
///   Google Calendar (e.g. an assistant that reads email) can feed Ninth this way.
@MainActor
@Observable
final class CalendarService {
    struct Upcoming: Identifiable, Hashable, Sendable {
        var id: String
        var title: String
        var start: Date
        var end: Date
        var location: String?
        var calendarName: String
        var isAllDay: Bool
    }

    private let store = EKEventStore()
    private(set) var authorized = false
    private(set) var upcoming: [Upcoming] = []
    private(set) var calendarNames: [String] = []

    /// Name of the bridge calendar. Editable in Settings.
    var bridgeCalendarName: String {
        didSet { UserDefaults.standard.set(bridgeCalendarName, forKey: "calendar.bridgeName") }
    }

    private var importedIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "calendar.imported") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "calendar.imported") }
    }

    init() {
        bridgeCalendarName = UserDefaults.standard.string(forKey: "calendar.bridgeName") ?? "Ninth"
        authorized = Self.hasReadAccess
    }

    static var hasReadAccess: Bool {
        let s = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, *) { return s == .fullAccess }
        return s == .authorized
    }

    var statusText: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: "Connected"
        case .writeOnly: "Write-only — Ninth needs full access"
        case .denied, .restricted: "Denied — enable in Settings › Ninth › Calendars"
        case .notDetermined: "Not connected"
        @unknown default: "Unknown"
        }
    }

    /// Last connect attempt's problem, shown under the Connect button.
    private(set) var connectMessage: String?

    /// Asks for full calendar access, or explains / opens Settings when iOS won't ask again.
    /// Returns true when Ninth can read the calendar.
    @discardableResult
    func requestAccess() async -> Bool {
        let before = EKEventStore.authorizationStatus(for: .event)
        Log.info("Calendar connect tapped; status before: \(before.rawValue)", category: "calendar")
        switch before {
        case .fullAccess, .authorized:
            authorized = true
            connectMessage = nil
        case .denied, .restricted, .writeOnly:
            // iOS never shows the prompt again once answered; only Settings can change it.
            connectMessage = before == .writeOnly
                ? "Calendar is set to “Add Events Only”. Opening Settings — choose Full Access."
                : "Calendar access was turned off. Opening Settings — set Calendars to Full Access."
            Log.warning("Calendar access \(before.rawValue); sending to Settings", category: "calendar")
            await openSettings()
        case .notDetermined:
            do {
                let granted = try await store.requestFullAccessToEvents()
                authorized = granted
                connectMessage = granted ? nil : "No worries — you can turn it on later in Settings › Ninth › Calendars."
                Log.notice("Calendar access granted: \(granted)", category: "calendar")
            } catch {
                connectMessage = "iOS refused the request: \(error.localizedDescription)"
                Log.error("Calendar access request failed: \(error)", category: "calendar")
            }
        @unknown default:
            connectMessage = "Unknown calendar permission state (\(before.rawValue))."
        }
        // Re-read from scratch: a fresh store sees newly granted access.
        if Self.hasReadAccess { store.reset() }
        await refresh(vault: nil)
        return authorized
    }

    private func openSettings() async {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        await UIApplication.shared.open(url)
    }

    /// Reloads upcoming events; with a vault, also imports new bridge events.
    func refresh(vault: VaultStore?, importBridge: Bool = true) async {
        authorized = Self.hasReadAccess
        guard authorized else { upcoming = []; return }
        connectMessage = nil
        let now = Date()
        let calendars = store.calendars(for: .event)
        calendarNames = calendars.map(\.title).sorted()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: now.addingTimeInterval(14 * 86_400), calendars: nil)
        let events = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
        upcoming = events.compactMap { e in
            guard e.endDate > now else { return nil }
            return Upcoming(id: e.calendarItemIdentifier + "@" + String(Int(e.startDate.timeIntervalSince1970)),
                            title: e.title ?? "Untitled", start: e.startDate, end: e.endDate,
                            location: e.location, calendarName: e.calendar.title, isAllDay: e.isAllDay)
        }
        SharedStore.defaults?.set(nextClassLine, forKey: SharedStore.Key.nextUp)
        if let vault, importBridge { await importBridgeEvents(events.filter { $0.calendar.title.caseInsensitiveCompare(bridgeCalendarName) == .orderedSame }, vault: vault) }
    }

    /// Next non-bridge, non-all-day event that hasn't ended.
    var nextUp: Upcoming? {
        upcoming.first { !$0.isAllDay && $0.calendarName.caseInsensitiveCompare(bridgeCalendarName) != .orderedSame }
    }

    var todaysEvents: [Upcoming] {
        let cal = ReminderPlanner.calendar
        return upcoming.filter { cal.isDateInToday($0.start) && !$0.isAllDay && $0.calendarName.caseInsensitiveCompare(bridgeCalendarName) != .orderedSame }
    }

    var nextClassLine: String? {
        guard let next = nextUp else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_MY")
        f.timeZone = NoteDate.timeZone
        f.dateFormat = ReminderPlanner.calendar.isDateInToday(next.start) ? "h:mm a" : "EEE h:mm a"
        return "\(next.title) · \(f.string(from: next.start))\(next.location.map { " · \($0)" } ?? "")"
    }

    private func importBridgeEvents(_ events: [EKEvent], vault: VaultStore) async {
        var done = importedIDs
        var count = 0
        for e in events {
            let key = e.calendarItemIdentifier + "@" + String(Int(e.startDate.timeIntervalSince1970))
            guard !done.contains(key) else { continue }
            let id = NinthID.make()
            let draft = CaptureDraft(text: [e.title, e.notes].compactMap { $0 }.joined(separator: "\n\n"),
                                     kind: .deadline, title: e.title ?? "Deadline",
                                     due: e.isAllDay ? e.startDate : e.startDate, dueHasTime: !e.isAllDay,
                                     subject: CaptureRouter.extractSubject(e.title ?? ""), amount: nil, people: [],
                                     confidence: 1)
            guard case .newNote(let folder, let title, var note) = NoteWriter.output(for: draft, id: id) else { continue }
            note["source"] = "calendar:\(e.calendar.title)"
            do {
                _ = try await vault.io.createNote(note, folder: folder, title: title)
                if let due = draft.due {
                    await ReminderScheduler.schedule(id: id, reminders: ReminderPlanner.plan(kind: .deadline, title: title, due: due, hasTime: draft.dueHasTime))
                }
                done.insert(key)
                count += 1
            } catch {
                Log.error("Bridge import failed: \(error.localizedDescription)", category: "calendar")
            }
        }
        importedIDs = done
        if count > 0 { Log.notice("Imported \(count) deadline(s) from the \(bridgeCalendarName) calendar", category: "calendar") }
    }
}
