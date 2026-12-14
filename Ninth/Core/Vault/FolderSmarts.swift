import Foundation

/// Makes folder picking forgiving: people often pick the parent ("Obsidian") instead of the
/// vault ("My vault") inside it.
enum FolderSmarts {
    /// Non-hidden subfolders of `url`.
    static func subfolders(of url: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey],
                                                                   options: [.skipsHiddenFiles])) ?? []
        return items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func isObsidianVault(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.appendingPathComponent(".obsidian").path)
    }

    /// If `picked` isn't a vault but holds exactly one vault (or is Obsidian's app folder with a
    /// single folder in it), the subfolder name to use instead. Nil = use `picked` itself.
    static func vaultSubfolder(in picked: URL) -> String? {
        if isObsidianVault(picked) { return nil }
        let subs = subfolders(of: picked)
        let vaults = subs.filter(isObsidianVault)
        if vaults.count == 1 { return vaults[0].lastPathComponent }
        if vaults.isEmpty, subs.count == 1, picked.lastPathComponent.lowercased() == "obsidian" { return subs[0].lastPathComponent }
        return nil
    }
}
