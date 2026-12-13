import Foundation

/// Well-known on-device folders. The Obsidian vault arrives in Phase 1;
/// until then logs and bug reports live in Documents (visible in the Files app).
enum Paths {
    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var applicationSupport: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Documents/Logs — rolling log, bug reports, crash diagnostics.
    static var logs: URL { ensure(documents.appendingPathComponent("Logs", isDirectory: true)) }

    /// Application Support/Models — downloaded GGUF models (not backed up to iCloud).
    static var models: URL {
        let url = ensure(applicationSupport.appendingPathComponent("Models", isDirectory: true))
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
        return url
    }

    /// Application Support/Probe — capability probe results per build.
    static var probe: URL { ensure(applicationSupport.appendingPathComponent("Probe", isDirectory: true)) }

    @discardableResult
    private static func ensure(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
