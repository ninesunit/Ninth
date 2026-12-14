import Foundation

/// All vault file access goes through here: coordinated (iCloud-safe), off the main
/// thread, never overwriting a file Ninth didn't mean to replace.
actor VaultIO {
    enum IOError: LocalizedError {
        case notInVault(String)
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .notInVault(let p): "\(p) is outside the vault."
            case .unreadable(let p): "Couldn't read \(p)."
            }
        }
    }

    let root: URL

    init(root: URL) {
        self.root = root.standardizedFileURL
    }

    func url(_ relativePath: String) -> URL {
        root.appendingPathComponent(relativePath)
    }

    // MARK: Layout

    /// Creates missing folders and starter files. Never touches existing files.
    func ensureLayout() throws -> [String] {
        var created: [String] = []
        let fm = FileManager.default
        for folder in VaultLayout.folders {
            let u = url(folder)
            if !fm.fileExists(atPath: u.path) {
                try fm.createDirectory(at: u, withIntermediateDirectories: true)
                created.append(folder + "/")
            }
        }
        for file in VaultLayout.defaultFiles {
            let u = url(file.path)
            if !exists(u) {
                try coordinatedWrite(Data(file.contents.utf8), to: u)
                created.append(file.path)
            }
        }
        return created
    }

    // MARK: Read / write

    func exists(_ relativePath: String) -> Bool { exists(url(relativePath)) }

    private func exists(_ u: URL) -> Bool {
        if FileManager.default.fileExists(atPath: u.path) { return true }
        // An iCloud file that isn't downloaded yet shows up as a placeholder.
        let placeholder = u.deletingLastPathComponent().appendingPathComponent(".\(u.lastPathComponent).icloud")
        return FileManager.default.fileExists(atPath: placeholder.path)
    }

    func readText(_ relativePath: String) throws -> String {
        let u = url(relativePath)
        try downloadIfNeeded(u)
        let data = try coordinatedRead(u)
        guard let text = String(data: data, encoding: .utf8) else { throw IOError.unreadable(relativePath) }
        return text
    }

    func readNote(_ relativePath: String) throws -> MarkdownNote {
        MarkdownNote(parsing: try readText(relativePath))
    }

    func writeText(_ text: String, to relativePath: String) throws {
        let u = url(relativePath)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try coordinatedWrite(Data(text.utf8), to: u)
    }

    /// Writes a new note under `folder`, choosing a unique file name. Returns the relative path.
    func createNote(_ note: MarkdownNote, folder: String, title: String) throws -> String {
        let base = FileNames.sanitize(title)
        var name = "\(base).md"
        var n = 2
        while exists("\(folder)/\(name)") {
            name = "\(base) \(n).md"
            n += 1
        }
        let path = "\(folder)/\(name)"
        try writeText(note.serialized(), to: path)
        return path
    }

    /// Appends text to a file (creating it with `header` if missing). Used for Inbox,
    /// Journal and monthly logs, so Nines' own lines in those files are never rewritten.
    func append(_ text: String, to relativePath: String, header: String) throws {
        let u = url(relativePath)
        if exists(u) {
            var current = try readText(relativePath)
            if !current.isEmpty && !current.hasSuffix("\n") { current += "\n" }
            try writeText(current + text, to: relativePath)
        } else {
            try writeText(header + text, to: relativePath)
        }
    }

    /// Updates frontmatter keys of an existing note, keeping everything else.
    func updateFrontmatter(_ relativePath: String, _ changes: [String: String?]) throws {
        var note = try readNote(relativePath)
        for (k, v) in changes { note[k] = v }
        note["updated"] = NoteDate.format(Date(), includeTime: true)
        try writeText(note.serialized(), to: relativePath)
    }

    /// Relative paths of every .md file under `folder` (recursive).
    func markdownFiles(in folder: String) -> [String] {
        let base = url(folder)
        guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        var out: [String] = []
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        for case let u as URL in e where u.pathExtension.lowercased() == "md" {
            let p = u.standardizedFileURL.path
            if p.hasPrefix(rootPath) { out.append(String(p.dropFirst(rootPath.count))) }
        }
        return out.sorted()
    }

    // MARK: Coordination

    private func downloadIfNeeded(_ u: URL) throws {
        let values = try? u.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        if let status = values?.ubiquitousItemDownloadingStatus, status != .current {
            try? FileManager.default.startDownloadingUbiquitousItem(at: u)
            // Wait briefly for small Markdown files.
            for _ in 0..<50 {
                if FileManager.default.fileExists(atPath: u.path) { break }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
    }

    private func coordinatedRead(_ u: URL) throws -> Data {
        var coordError: NSError?
        var result: Result<Data, Error> = .failure(IOError.unreadable(u.lastPathComponent))
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: u, options: [], error: &coordError) { actual in
            result = Result { try Data(contentsOf: actual) }
        }
        if let coordError { throw coordError }
        return try result.get()
    }

    private func coordinatedWrite(_ data: Data, to u: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: u, options: [.forReplacing], error: &coordError) { actual in
            do { try data.write(to: actual, options: .atomic) } catch { writeError = error }
        }
        if let coordError { throw coordError }
        if let writeError { throw writeError }
    }
}
