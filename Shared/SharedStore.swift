import Foundation

/// Tiny key-value bridge between the app and the widget extension via the App Group.
/// If the App Group entitlement wasn't granted by the signing service, `defaults` is nil
/// and everything degrades to no-ops (the capability probe reports it).
enum SharedStore {
    static let appGroupID = "group.com.ninesunit.ninth"

    enum Key {
        static let lastAppOpen = "shared.lastAppOpen"
        static let lastWidgetRender = "shared.lastWidgetRender"
        static let greeting = "shared.greeting"
        static let probeSummary = "shared.probeSummary"
        static let creatureSprite = "shared.creatureSprite"
        static let creatureName = "shared.creatureName"
        static let nextUp = "shared.nextUp"
    }

    static var defaults: UserDefaults? {
        // UserDefaults(suiteName:) returns a usable object even without the entitlement,
        // so check the container URL to know whether the group is real.
        guard isAvailable else { return nil }
        return UserDefaults(suiteName: appGroupID)
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    static var isAvailable: Bool { containerURL != nil }
}
