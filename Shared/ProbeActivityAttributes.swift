import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Live Activity used by the capability probe ("Test Live Activity").
/// Later phases add NextClass / Focus / Jog activities next to this.
struct ProbeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var label: String
        var endsAt: Date
    }

    var title: String
}
#endif
