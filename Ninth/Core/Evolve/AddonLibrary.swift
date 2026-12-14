import Foundation
import Observation

/// The add-on store: lists add-ons published in the repo's `addons-library/`, installs them into the
/// vault, and keeps installed ones up to date by itself. New features without reinstalling the app.
struct LibraryEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var version: String
    var description: String
    var permissions: [String]
    var files: [String]
}

struct LibraryIndex: Codable, Sendable {
    var version: Int
    var addons: [LibraryEntry]
}

enum AddonLibraryMath {
    /// "1.10.0" > "1.9.2"
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// Only plain file names inside the add-on folder (no "../", no sub-paths).
    static func isSafeFile(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\\") && !name.hasPrefix(".") && name.count < 80
    }

    static func isSafeID(_ id: String) -> Bool {
        !id.isEmpty && id.count < 60 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }
}

@MainActor
@Observable
final class AddonLibrary {
    static let base = "https://raw.githubusercontent.com/ninesunit/Ninth/HEAD/addons-library"

    private(set) var entries: [LibraryEntry] = []
    private(set) var status: String?
    private(set) var busy = false
    var autoUpdate: Bool = UserDefaults.standard.object(forKey: "addon.autoUpdate") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoUpdate, forKey: "addon.autoUpdate") }
    }

    private let vault: VaultStore
    private let store: AddonStore

    init(vault: VaultStore, store: AddonStore) {
        self.vault = vault
        self.store = store
    }

    /// Installed version of a library add-on, if any.
    func installedVersion(_ id: String) -> String? {
        store.addons.first { $0.folder == "Ninth/Addons/\(id)" }?.manifest.version
    }

    func fetchIndex() async {
        guard let url = URL(string: "\(Self.base)/index.json") else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { status = "Add-on store unreachable right now."; return }
            let index = try JSONDecoder().decode(LibraryIndex.self, from: data)
            entries = index.addons.filter { AddonLibraryMath.isSafeID($0.id) }
            status = nil
        } catch {
            status = "Add-on store unreachable right now."
            Log.warning("Add-on index fetch failed: \(error.localizedDescription)", category: "addons")
        }
    }

    func install(_ e: LibraryEntry) async {
        guard vault.isLinked, AddonLibraryMath.isSafeID(e.id) else { status = "Link your vault first — add-ons live there."; return }
        busy = true
        defer { busy = false }
        var files: [(String, Data)] = []
        for f in e.files where AddonLibraryMath.isSafeFile(f) {
            guard let url = URL(string: "\(Self.base)/\(e.id)/\(f)"),
                  let result = try? await URLSession.shared.data(from: url),
                  (result.1 as? HTTPURLResponse)?.statusCode == 200, result.0.count < 512_000 else {
                status = "Couldn't download \(e.name)."
                return
            }
            files.append((f, result.0))
        }
        do {
            for (f, data) in files { try await vault.io.writeData(data, to: "Ninth/Addons/\(e.id)/\(f)") }
            var fromLibrary = Set(UserDefaults.standard.stringArray(forKey: "addon.fromLibrary") ?? [])
            fromLibrary.insert(e.id)
            UserDefaults.standard.set(Array(fromLibrary), forKey: "addon.fromLibrary")
            await store.reload()
            status = "\(e.name) \(e.version) installed."
            Log.notice("Add-on installed from library: \(e.id) \(e.version)", category: "addons")
        } catch {
            status = "Couldn't save \(e.name) to the vault."
        }
    }

    /// Called on refresh (at most every 6 h): updates library add-ons that have a newer version.
    /// Never touches add-ons Nines wrote himself.
    func autoUpdateIfDue() async {
        guard autoUpdate, vault.isLinked else { return }
        let key = "addon.lastAutoUpdate"
        if let last = UserDefaults.standard.object(forKey: key) as? Date, Date().timeIntervalSince(last) < 6 * 3600 { return }
        UserDefaults.standard.set(Date(), forKey: key)
        await fetchIndex()
        let fromLibrary = Set(UserDefaults.standard.stringArray(forKey: "addon.fromLibrary") ?? [])
        for e in entries where fromLibrary.contains(e.id) {
            if let v = installedVersion(e.id), AddonLibraryMath.isNewer(e.version, than: v) {
                await install(e)
            }
        }
    }
}
