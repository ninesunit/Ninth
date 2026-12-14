import Foundation
import GRDB
import NaturalLanguage

/// Keeps the `note` table (+ FTS + embedding chunks) in step with the vault.
/// Incremental: only files whose modification date changed are re-read, so external edits
/// from Obsidian are picked up on the next refresh (CLAUDE.md §8.2).
actor NoteIndexer {
    let db: AppDatabase

    init(db: AppDatabase) { self.db = db }

    struct Report: Sendable { var scanned = 0; var updated = 0; var removed = 0 }

    func sync(io: VaultIO) async -> Report {
        var report = Report()
        let paths = await io.markdownFiles(in: "")
            .filter { !$0.hasPrefix("Ninth/System/") && !$0.hasPrefix(".") }
        report.scanned = paths.count

        let known: [String: Double] = (try? await db.reader.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT path, modified FROM note").map { ($0["path"] as String, $0["modified"] as Double) })
        }) ?? [:]

        for path in paths {
            let url = await io.url(path)
            let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
            if let old = known[path], abs(old - mtime) < 0.5 { continue }
            guard let text = try? await io.readText(path) else { continue }
            let record = Self.record(path: path, text: text, modified: mtime)
            let chunks = Self.chunks(of: record)
            let vectors = chunks.map { Embeddings.vector(for: $0).map(Embeddings.data) }
            do {
                try await db.writer.write { db in
                    try record.save(db)
                    try ChunkRecord.filter(Column("notePath") == path).deleteAll(db)
                    for (i, c) in chunks.enumerated() {
                        var chunk = ChunkRecord(id: nil, notePath: path, idx: i, text: c, vector: vectors[i])
                        try chunk.insert(db)
                    }
                }
                report.updated += 1
            } catch {
                Log.warning("Index \(path) failed: \(error.localizedDescription)", category: "index")
            }
        }

        // "@…" paths are indexed files from outside the vault (e.g. the uni folder): not ours to prune.
        let gone = Set(known.keys.filter { !$0.hasPrefix("@") }).subtracting(paths)
        if !gone.isEmpty {
            _ = try? await db.writer.write { db in
                try NoteRecord.filter(keys: Array(gone)).deleteAll(db)
            }
            report.removed = gone.count
        }
        if report.updated + report.removed > 0 {
            Log.info("Indexed vault: \(report.updated) updated, \(report.removed) removed, \(report.scanned) total", category: "index")
        }
        return report
    }

    func rebuild(io: VaultIO) async -> Report {
        _ = try? await db.writer.write { db in try NoteRecord.deleteAll(db) }
        return await sync(io: io)
    }

    // MARK: Pure helpers (unit-tested)

    static func record(path: String, text: String, modified: Double) -> NoteRecord {
        let note = MarkdownNote(parsing: text)
        let filename = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        let title = note.body.split(separator: "\n").first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) } ?? filename
        let folder = (path as NSString).deletingLastPathComponent
        let type = note["type"] ?? Self.inferType(folder: folder)
        return NoteRecord(
            path: path,
            ninthID: note["ninth_id"],
            type: type,
            title: title,
            body: plainText(note.body),
            subject: note["subject"],
            status: note["status"],
            due: note["due"].flatMap(NoteDate.parse),
            created: note["created"].flatMap(NoteDate.parse) ?? note["date"].flatMap(NoteDate.parse) ?? Self.dateFromFilename(filename),
            modified: modified,
            folder: folder
        )
    }

    static func inferType(folder: String) -> String? {
        if folder.hasPrefix("Journal") { return "journal" }
        if folder.hasPrefix("Uni/Deadlines") { return "deadline" }
        if folder.hasPrefix("Tasks") { return "task" }
        if folder.hasPrefix("Events") { return "event" }
        if folder.hasPrefix("Ideas") { return "idea" }
        if folder.hasPrefix("Music") { return "song_idea" }
        if folder.hasPrefix("Food/Places") { return "place" }
        if folder.hasPrefix("People") { return "person" }
        return nil
    }

    static func dateFromFilename(_ name: String) -> Date? {
        guard name.count >= 10 else { return nil }
        return NoteDate.parse(String(name.prefix(10)))
    }

    /// Markdown → readable text for search and prompts (keeps words, drops syntax).
    static func plainText(_ markdown: String) -> String {
        var s = markdown
        s = s.replacingOccurrences(of: "<!--[\\s\\S]*?-->", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "!\\[[^\\]]*\\]\\([^)]*\\)", with: "", options: .regularExpression)      // images
        s = s.replacingOccurrences(of: "\\[\\[([^\\]|]+)\\|?([^\\]]*)\\]\\]", with: "$1", options: .regularExpression) // wikilinks
        s = s.replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)    // links
        s = s.replacingOccurrences(of: "(?m)^#{1,6}\\s*", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?m)^\\s*[-*+]\\s+\\[[ xX]\\]\\s*", with: "• ", options: .regularExpression)
        s = s.replacingOccurrences(of: "[*_`]{1,3}", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// ~400-character chunks on paragraph boundaries, prefixed with the title for context.
    static func chunks(of note: NoteRecord, size: Int = 400) -> [String] {
        let paragraphs = note.body.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var out: [String] = []
        var current = ""
        for p in paragraphs {
            if current.count + p.count > size, !current.isEmpty {
                out.append(current)
                current = ""
            }
            current += (current.isEmpty ? "" : "\n") + (p.count > size * 2 ? String(p.prefix(size * 2)) : p)
        }
        if !current.isEmpty { out.append(current) }
        if out.isEmpty { out = [note.title] }
        return out.map { "\(note.title): \($0)" }
    }
}

/// On-device sentence embeddings (Apple NLEmbedding) for semantic search.
enum Embeddings {
    nonisolated(unsafe) private static let model = NLEmbedding.sentenceEmbedding(for: .english)
    private static let lock = NSLock()

    static var isAvailable: Bool { model != nil }

    static func vector(for text: String) -> [Float]? {
        lock.lock(); defer { lock.unlock() }
        guard let model, let v = model.vector(for: String(text.prefix(1000))) else { return nil }
        return v.map(Float.init)
    }

    static func data(_ v: [Float]) -> Data { v.withUnsafeBufferPointer { Data(buffer: $0) } }

    static func floats(_ d: Data) -> [Float] {
        d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in 0..<a.count { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        let denom = (na.squareRoot() * nb.squareRoot())
        return denom > 0 ? dot / denom : 0
    }
}
