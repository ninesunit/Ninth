import Foundation
import Observation

/// Where Ninth's notes live.
///
/// - **Linked:** a folder Nines picked once (his Obsidian vault in iCloud Drive), kept
///   via a security-scoped bookmark.
/// - **On this phone:** until he links one, notes go to `Documents/NinthVault`
///   (Files › On My iPhone › Ninth), with the same layout. Linking later offers to
///   copy those notes across (never overwriting).
@MainActor
@Observable
final class VaultStore {
    enum Mode: Equatable {
        case local
        case linked(name: String)
    }

    private(set) var mode: Mode = .local
    private(set) var io: VaultIO
    private(set) var lastError: String?
    private(set) var localNoteCount = 0

    private static let bookmarkKey = "vault.bookmark"
    private static let subpathKey = "vault.subpath"

    private static func applySubpath(_ url: URL) -> URL {
        guard let sub = UserDefaults.standard.string(forKey: subpathKey), !sub.isEmpty else { return url }
        return url.appendingPathComponent(sub, isDirectory: true)
    }
    private var scopedURL: URL?

    static var localRoot: URL { Paths.documents.appendingPathComponent("NinthVault", isDirectory: true) }

    init() {
        io = VaultIO(root: VaultStore.localRoot)
        if let picked = Self.resolveBookmark() {
            if picked.startAccessingSecurityScopedResource() { scopedURL = picked }
            let url = Self.applySubpath(picked)
            io = VaultIO(root: url)
            mode = .linked(name: url.lastPathComponent)
            Log.notice("Vault linked: \(url.lastPathComponent)", category: "vault")
        } else {
            Log.info("Using on-phone vault (Documents/NinthVault)", category: "vault")
        }
    }

    var isLinked: Bool { if case .linked = mode { true } else { false } }

    var displayName: String {
        switch mode {
        case .local: "On this phone"
        case .linked(let name): name
        }
    }

    /// Creates missing folders + starter files.
    func prepare() async {
        await migrateNinthFolder()
        do {
            let created = try await io.ensureLayout()
            if !created.isEmpty {
                Log.notice("Vault layout: created \(created.count) item(s)", category: "vault")
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            Log.error("Vault layout failed: \(error.localizedDescription)", category: "vault")
        }
        await refreshLocalCount()
    }

    /// Ninth was renamed to Nyx: move the app's own folder `Ninth/` → `Nyx/` once, coordinated so iCloud
    /// stays happy. Never merges or overwrites: if both exist, nothing moves.
    private func migrateNinthFolder() async {
        let old = await io.url("Ninth"), new = await io.url("Nyx")
        let fm = FileManager.default
        guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { return }
        var coordError: NSError?
        var moveError: Error?
        NSFileCoordinator().coordinate(writingItemAt: old, options: .forMoving, writingItemAt: new, options: .forReplacing, error: &coordError) { from, to in
            do { try fm.moveItem(at: from, to: to) } catch { moveError = error }
        }
        if let e = coordError ?? (moveError as NSError?) {
            Log.error("Couldn't move Ninth/ to Nyx/: \(e.localizedDescription)", category: "vault")
        } else {
            Log.notice("Moved the vault's Ninth/ folder to Nyx/", category: "vault")
        }
    }

    func refreshLocalCount() async {
        let local = VaultIO(root: VaultStore.localRoot)
        localNoteCount = await local.markdownFiles(in: "").filter { !$0.hasPrefix("Nyx/") }.count
    }

    /// Link the folder Nines picked in the Files picker.
    func link(_ picked: URL) async {
        let scoped = picked.startAccessingSecurityScopedResource()
        do {
            let data = try picked.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            if let old = scopedURL, old != picked { old.stopAccessingSecurityScopedResource() }
            scopedURL = scoped ? picked : nil
            // Picked the "Obsidian" app folder instead of the vault? Step into the vault inside it.
            let sub = FolderSmarts.vaultSubfolder(in: picked)
            UserDefaults.standard.set(sub, forKey: Self.subpathKey)
            let url = sub.map { picked.appendingPathComponent($0, isDirectory: true) } ?? picked
            io = VaultIO(root: url)
            mode = .linked(name: url.lastPathComponent)
            Log.notice("Linked vault \(url.lastPathComponent)\(sub == nil ? "" : " (inside \(picked.lastPathComponent))")", category: "vault")
            await prepare()
        } catch {
            if scoped { picked.stopAccessingSecurityScopedResource() }
            lastError = "Couldn't remember that folder: \(error.localizedDescription)"
            Log.error("Vault link failed: \(error.localizedDescription)", category: "vault")
        }
    }

    func unlink() {
        UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
        UserDefaults.standard.removeObject(forKey: Self.subpathKey)
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = nil
        io = VaultIO(root: VaultStore.localRoot)
        mode = .local
        Log.notice("Vault unlinked; back to on-phone vault", category: "vault")
    }

    /// Copies notes from the on-phone vault into the linked one. Skips anything that
    /// already exists there. Returns how many files were copied.
    func copyLocalNotesToLinked() async -> Int {
        guard isLinked else { return 0 }
        let local = VaultIO(root: VaultStore.localRoot)
        let target = io
        var copied = 0
        for path in await local.markdownFiles(in: "") where !path.hasPrefix("Nyx/Brain/") && path != "Nyx/Inbox.md" {
            guard !(await target.exists(path)) else { continue }
            do {
                let text = try await local.readText(path)
                try await target.writeText(text, to: path)
                copied += 1
            } catch {
                Log.warning("Copy \(path) failed: \(error.localizedDescription)", category: "vault")
            }
        }
        Log.notice("Copied \(copied) note(s) from the on-phone vault", category: "vault")
        return copied
    }

    private static func resolveBookmark() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                UserDefaults.standard.set(fresh, forKey: bookmarkKey)
            }
            return url
        } catch {
            Log.error("Vault bookmark broken: \(error.localizedDescription). Falling back to on-phone vault.", category: "vault")
            return nil
        }
    }

    /// For the debug screen / bug report.
    var statusSummary: String {
        "\(displayName)\(lastError.map { " — error: \($0)" } ?? "")"
    }
}
