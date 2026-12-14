import Foundation
import Observation

/// Feature flags for anything risky or entitlement-dependent (CLAUDE.md §16.5).
/// Toggle them from the hidden Debug screen.
@MainActor
@Observable
final class FeatureFlags {
    enum Flag: String, CaseIterable, Identifiable, Sendable {
        case localLLM = "flag.localLLM"
        case metalOffload = "flag.metalOffload"
        case healthProbe = "flag.healthProbe"
        case liveActivities = "flag.liveActivities"
        case autoProbeOnNewBuild = "flag.autoProbeOnNewBuild"
        case unloadModelOnMemoryWarning = "flag.unloadModelOnMemoryWarning"
        case morningBriefing = "flag.morningBriefing"
        case calendarBridge = "flag.calendarBridge"
        case faceIDPrivate = "flag.faceIDPrivate"
        case appLock = "flag.appLock"
        case weather = "flag.weather"
        case updateCheck = "flag.updateCheck"
        case nightBriefing = "flag.nightBriefing"
        case sounds = "flag.sounds"

        var id: String { rawValue }

        var title: String {
            switch self {
            case .localLLM: "Local AI model"
            case .metalOffload: "Run model on GPU (Metal)"
            case .healthProbe: "Probe Apple Health"
            case .liveActivities: "Live Activities"
            case .autoProbeOnNewBuild: "Auto capability check on new build"
            case .unloadModelOnMemoryWarning: "Unload model on memory warning"
            case .morningBriefing: "Morning briefing (8:00)"
            case .calendarBridge: "Import deadlines from the Ninth calendar"
            case .faceIDPrivate: "Face ID for weight, journal and money"
            case .appLock: "Face ID to open Ninth"
            case .weather: "Weather for jog windows (Open-Meteo)"
            case .updateCheck: "Check GitHub for app updates"
            case .nightBriefing: "Night briefing about tomorrow"
            case .sounds: "Sound effects"
            }
        }

        var defaultValue: Bool {
            switch self {
            case .faceIDPrivate, .appLock: false
            default: true
            }
        }
    }

    private let defaults: UserDefaults
    private var values: [Flag: Bool] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for flag in Flag.allCases {
            values[flag] = defaults.object(forKey: flag.rawValue) as? Bool ?? flag.defaultValue
        }
    }

    func isOn(_ flag: Flag) -> Bool { values[flag] ?? flag.defaultValue }

    func set(_ flag: Flag, _ on: Bool) {
        values[flag] = on
        defaults.set(on, forKey: flag.rawValue)
        Log.notice("Flag \(flag.rawValue) = \(on)", category: "flags")
    }

    func resetAll() {
        for flag in Flag.allCases {
            defaults.removeObject(forKey: flag.rawValue)
            values[flag] = flag.defaultValue
        }
    }

    var summary: [(String, Bool)] { Flag.allCases.map { ($0.rawValue, isOn($0)) } }
}
