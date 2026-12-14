import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// One Live Activity type for everything time-boxed: next class, focus timer, jog timer.
/// Data is passed directly by the app (no App Group needed).
struct NinthActivityAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable { case nextClass, focus, jog, rest }

    struct ContentState: Codable, Hashable {
        var title: String
        var subtitle: String
        var start: Date
        var end: Date
        /// Asset name of the creature sprite (bundled in the widget extension too).
        var sprite: String
        var accentHex: UInt32
        /// Running timers count up from `start` instead of down to `end`.
        var countsUp: Bool? = nil
    }

    var kind: Kind
}
#endif
