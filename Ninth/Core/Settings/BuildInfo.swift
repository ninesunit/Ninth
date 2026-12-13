import Foundation

/// Version / build / git SHA baked in by CI, plus device identity.
struct BuildInfo: Sendable, Codable, Hashable {
    var version: String
    var build: String
    var sha: String
    var deviceModel: String
    var systemVersion: String

    /// e.g. "0.1.0 (42) · a1b2c3d"
    var display: String { "\(version) (\(build)) · \(sha)" }

    /// Unique per installed build; used to re-run the capability probe after each install.
    var buildKey: String { "\(version)-\(build)-\(sha)" }

    static let current: BuildInfo = {
        let info = Bundle.main.infoDictionary ?? [:]
        return BuildInfo(
            version: info["CFBundleShortVersionString"] as? String ?? "?",
            build: info["CFBundleVersion"] as? String ?? "?",
            sha: info["NinthBuildSHA"] as? String ?? "local",
            deviceModel: BuildInfo.machineIdentifier(),
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString
        )
    }()

    /// Hardware identifier, e.g. "iPhone15,4" for iPhone 15.
    static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: &systemInfo.machine) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    /// Friendly name for the few devices we care about.
    var deviceName: String {
        switch deviceModel {
        case "iPhone15,4": "iPhone 15"
        case "iPhone15,5": "iPhone 15 Plus"
        case "iPhone16,1": "iPhone 15 Pro"
        case "iPhone16,2": "iPhone 15 Pro Max"
        case "x86_64", "arm64": "Simulator"
        default: deviceModel
        }
    }
}
