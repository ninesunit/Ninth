import Foundation
import ActivityKit

/// Starts/updates/ends Ninth's Live Activities. Feature-flagged; failures are logged, never fatal.
@MainActor
enum LiveActivities {
    static func start(kind: NinthActivityAttributes.Kind, title: String, subtitle: String, start: Date, end: Date, sprite: String, accent: UInt32, enabled: Bool, countsUp: Bool = false) {
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        Self.end(kind: kind)
        let state = NinthActivityAttributes.ContentState(title: title, subtitle: subtitle, start: start, end: end, sprite: sprite, accentHex: accent, countsUp: countsUp)
        do {
            _ = try Activity.request(attributes: NinthActivityAttributes(kind: kind),
                                     content: .init(state: state, staleDate: end.addingTimeInterval(600)))
            Log.info("Live Activity started: \(kind.rawValue) \(title)", category: "live")
        } catch {
            Log.warning("Live Activity failed: \(error.localizedDescription)", category: "live")
        }
    }

    static func end(kind: NinthActivityAttributes.Kind) {
        Task.detached { await endAll(kind) }
    }

    /// Runs off the main actor so the (non-Sendable) Activity values never cross actors.
    nonisolated static func endAll(_ kind: NinthActivityAttributes.Kind) async {
        for activity in Activity<NinthActivityAttributes>.activities where activity.attributes.kind == kind {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Updates the text of a running activity (e.g. run distance), off the main actor.
    static func update(kind: NinthActivityAttributes.Kind, title: String, subtitle: String) {
        Task.detached { await updateAll(kind, title, subtitle) }
    }

    nonisolated static func updateAll(_ kind: NinthActivityAttributes.Kind, _ title: String, _ subtitle: String) async {
        for activity in Activity<NinthActivityAttributes>.activities where activity.attributes.kind == kind {
            var state = activity.content.state
            state.title = title
            state.subtitle = subtitle
            await activity.update(.init(state: state, staleDate: nil))
        }
    }

    static func isRunning(_ kind: NinthActivityAttributes.Kind) -> Bool {
        Activity<NinthActivityAttributes>.activities.contains { $0.attributes.kind == kind && $0.activityState == .active }
    }

    static func accentHex(for lineColor: String) -> UInt32 {
        switch lineColor {
        case "purple": 0x9B7FD6
        case "green": 0x74C77F
        case "rose": 0xE8718F
        default: 0x8F6BFA
        }
    }
}
