import Foundation
import Observation
import GRDB

/// Makes reinstalls painless. With a linked vault (iCloud):
/// - the app database, creature/hero state and settings are backed up to
///   `Ninth/System/Backups/app-state/` whenever the app goes to the background (at most
///   every 10 minutes), and
/// - after a fresh install, linking the vault restores them automatically.
/// AI models live in `Ninth/System/Models/` so they're never downloaded twice.
@MainActor
@Observable
final class PersistenceService {
    static let folder = "Nyx/System/Backups/app-state"
    static let modelsFolder = "Nyx/System/Models"
    private static let settingPrefixes = ["flag.", "money.", "calendar.", "briefing.", "weather.", "places.", "body.", "addon.",
                                          "ai.", "uni.", "sound.", "modules.", "eat.", "hero.", "nyx.", "creature.", "debug."]

    private(set) var lastBackup: Date? = UserDefaults.standard.object(forKey: "persistence.lastBackup") as? Date
    private(set) var lastRestore: String?

    private let db: AppDatabase
    private let vault: VaultStore

    init(db: AppDatabase, vault: VaultStore) {
        self.db = db
        self.vault = vault
    }

    // MARK: Backup

    func backupIfDue(force: Bool = false) async {
        guard vault.isLinked else { return }
        if !force, let last = lastBackup, Date().timeIntervalSince(last) < 600 { return }
        let io = vault.io
        let dir = await io.url(Self.folder)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // Database: consistent snapshot via SQLite's backup API.
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ninth-backup.sqlite")
            try? FileManager.default.removeItem(at: tmp)
            let target = try DatabaseQueue(path: tmp.path)
            try db.writer.backup(to: target)
            try target.close()
            let data = try Data(contentsOf: tmp)
            try await io.writeData(data, to: "\(Self.folder)/ninth.sqlite")
            // App-only files.
            for name in ["creature.json", "hero.json"] {
                let url = Paths.applicationSupport.appendingPathComponent(name)
                if let d = try? Data(contentsOf: url) { try await io.writeData(d, to: "\(Self.folder)/\(name)") }
            }
            // Settings.
            let settings = UserDefaults.standard.dictionaryRepresentation().filter { k, _ in Self.settingPrefixes.contains { k.hasPrefix($0) } }
            let plist = try PropertyListSerialization.data(fromPropertyList: settings, format: .binary, options: 0)
            try await io.writeData(plist, to: "\(Self.folder)/settings.plist")
            try await io.writeText("""
            ---
            type: backup_info
            app: \(BuildInfo.current.display)
            date: \(NoteDate.format(Date(), includeTime: true))
            ---
            # App backup

            Nyx's database and settings, so a reinstall restores everything. Don't edit these files.

            """, to: "\(Self.folder)/README.md")
            lastBackup = Date()
            UserDefaults.standard.set(lastBackup, forKey: "persistence.lastBackup")
            Log.info("Backed up app state to the vault (\(DeviceStats.format(UInt64(data.count))) DB)", category: "backup")
        } catch {
            Log.error("Backup failed: \(error)", category: "backup")
        }
    }

    // MARK: Restore

    func backupExists() async -> Bool {
        guard vault.isLinked else { return false }
        return await vault.io.exists("\(Self.folder)/ninth.sqlite")
    }

    /// True when this install has no app data yet (fresh install / reinstall).
    var isFreshInstall: Bool {
        !UserDefaults.standard.bool(forKey: "persistence.hasLocalData")
    }

    func markHasLocalData() { UserDefaults.standard.set(true, forKey: "persistence.hasLocalData") }

    /// After linking the vault on a fresh install: restore DB, state files and settings.
    @discardableResult
    func restoreIfNeeded(force: Bool = false) async -> Bool {
        guard vault.isLinked, isFreshInstall || force else { return false }
        let io = vault.io
        guard await io.exists("\(Self.folder)/ninth.sqlite") else {
            markHasLocalData()
            return false
        }
        do {
            let data = try await io.readData("\(Self.folder)/ninth.sqlite")
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("ninth-restore.sqlite")
            try data.write(to: tmp, options: .atomic)
            let source = try DatabaseQueue(path: tmp.path)
            try source.backup(to: db.writer)
            try source.close()
            for name in ["creature.json", "hero.json"] {
                if let d = try? await io.readData("\(Self.folder)/\(name)") {
                    try d.write(to: Paths.applicationSupport.appendingPathComponent(name), options: .atomic)
                }
            }
            if let plist = try? await io.readData("\(Self.folder)/settings.plist"),
               let settings = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any] {
                for (k, v) in settings { UserDefaults.standard.set(v, forKey: k) }
            }
            markHasLocalData()
            lastRestore = "Restored your data from the vault backup."
            Log.notice("Restored app state from vault backup", category: "backup")
            NotificationCenter.default.post(name: .ninthDidRestore, object: nil)
            return true
        } catch {
            lastRestore = "Restore failed: \(error.localizedDescription)"
            Log.error("Restore failed: \(error)", category: "backup")
            return false
        }
    }
}

extension Notification.Name {
    static let ninthDidRestore = Notification.Name("ninthDidRestore")
}

extension VaultIO {
    func writeData(_ data: Data, to relativePath: String) throws {
        let u = url(relativePath)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: u, options: [.forReplacing], error: &coordError) { actual in
            do { try data.write(to: actual, options: .atomic) } catch { writeError = error }
        }
        if let coordError { throw coordError }
        if let writeError { throw writeError }
    }

    func readData(_ relativePath: String) throws -> Data {
        let u = url(relativePath)
        try? FileManager.default.startDownloadingUbiquitousItem(at: u)
        var coordError: NSError?
        var result: Result<Data, Error> = .failure(IOError.unreadable(relativePath))
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: u, options: [], error: &coordError) { actual in
            result = Result { try Data(contentsOf: actual) }
        }
        if let coordError { throw coordError }
        return try result.get()
    }
}
