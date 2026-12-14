import Foundation
import Observation

/// Checks Ninth's update source (the same apps.json FlareStore reads) at most every 3 hours.
/// FlareStore installs updates itself once the source is added; this just tells Nines there's
/// a new build and what changed. Feature-flagged (`flag.updateCheck`).
@MainActor
@Observable
final class UpdateService {
    static let sourceURL = URL(string: "https://github.com/ninesunit/Ninth/releases/download/source/apps.json")!
    static let releasesURL = URL(string: "https://github.com/ninesunit/Ninth/releases")!

    struct Available: Equatable { var version: String; var build: Int; var notes: String; var downloadURL: URL? }
    private(set) var available: Available?
    private var lastCheck: Date?

    func check(force: Bool = false) async {
        if !force, let lastCheck, Date().timeIntervalSince(lastCheck) < 3 * 3600 { return }
        lastCheck = Date()
        do {
            var request = URLRequest(url: Self.sourceURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, _) = try await URLSession.shared.data(for: request)
            available = Self.parse(data, currentBuild: Int(BuildInfo.current.build) ?? 0)
            if let a = available { Log.info("Update available: \(a.version) (\(a.build))", category: "update") }
        } catch {
            Log.debug("Update check failed: \(error.localizedDescription)", category: "update")
        }
    }

    /// Newest version in the source if its build number is higher than ours.
    nonisolated static func parse(_ data: Data, currentBuild: Int) -> Available? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let app = (obj["apps"] as? [[String: Any]])?.first,
              let v = (app["versions"] as? [[String: Any]])?.first,
              let version = v["version"] as? String,
              let build = Int(v["buildVersion"] as? String ?? "") else { return nil }
        guard build > currentBuild else { return nil }
        return Available(version: version, build: build, notes: v["localizedDescription"] as? String ?? "",
                         downloadURL: (v["downloadURL"] as? String).flatMap(URL.init(string:)))
    }
}
