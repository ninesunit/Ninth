import Foundation
import GRDB

/// Universal search over the vault index: keyword (FTS5) + meaning (embeddings) + recency.
struct BrainSearch: Sendable {
    let db: AppDatabase

    struct Hit: Identifiable, Sendable, Hashable {
        var path: String
        var title: String
        var snippet: String
        var type: String?
        var score: Double
        var id: String { path + "#" + snippet.prefix(20) }
    }

    func search(_ query: String, limit: Int = 20) async -> [Hit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let pattern = BrainSearch.ftsPattern(q)
        let qVec = Embeddings.vector(for: q)
        let now = Date()
        do {
            return try await db.reader.read { db in
                var scores: [String: (Hit, Double)] = [:]
                // Keyword hits.
                if let pattern {
                    let rows = try Row.fetchAll(db, sql: """
                        SELECT note.path, note.title, note.type, note.modified,
                               snippet(note_ft, 1, '', '', '…', 12) AS snip, bm25(note_ft) AS rank
                        FROM note_ft JOIN note ON note.rowid = note_ft.rowid
                        WHERE note_ft MATCH ? ORDER BY rank LIMIT 60
                        """, arguments: [pattern])
                    for (i, r) in rows.enumerated() {
                        let path: String = r["path"]
                        let hit = Hit(path: path, title: r["title"], snippet: r["snip"] ?? "", type: r["type"], score: 0)
                        let s = 1.0 - Double(i) / 80 + BrainSearch.recencyBoost(modified: r["modified"], now: now)
                        scores[path] = (hit, max(scores[path]?.1 ?? 0, s))
                    }
                }
                // Meaning hits.
                if let qVec {
                    let rows = try Row.fetchAll(db, sql: """
                        SELECT chunk.notePath, chunk.text, chunk.vector, note.title, note.type, note.modified
                        FROM chunk JOIN note ON note.path = chunk.notePath WHERE chunk.vector IS NOT NULL
                        """)
                    for r in rows {
                        guard let data: Data = r["vector"] else { continue }
                        let sim = Double(Embeddings.cosine(qVec, Embeddings.floats(data)))
                        guard sim > 0.35 else { continue }
                        let path: String = r["notePath"]
                        let s = sim + BrainSearch.recencyBoost(modified: r["modified"], now: now)
                        if s > (scores[path]?.1 ?? 0) {
                            let text: String = r["text"]
                            let hit = Hit(path: path, title: r["title"], snippet: String(text.prefix(160)), type: r["type"], score: 0)
                            scores[path] = (hit, s)
                        }
                    }
                }
                return scores.values
                    .map { var h = $0.0; h.score = $0.1; return h }
                    .sorted { $0.score > $1.score }
                    .prefix(limit)
                    .map { $0 }
            }
        } catch {
            Log.error("Search failed: \(error.localizedDescription)", category: "search")
            return []
        }
    }

    /// Top chunks for Ask Ninth (RAG): best-matching passages with their note paths.
    func retrieve(_ question: String, k: Int = 5) async -> [(path: String, title: String, text: String)] {
        let hits = await search(question, limit: k * 2)
        guard !hits.isEmpty else { return [] }
        let paths = hits.prefix(k).map(\.path)
        let qVec = Embeddings.vector(for: question)
        return (try? await db.reader.read { db in
            var out: [(path: String, title: String, text: String)] = []
            for path in paths {
                let rows = try Row.fetchAll(db, sql: "SELECT chunk.text, chunk.vector, note.title FROM chunk JOIN note ON note.path = chunk.notePath WHERE notePath = ?", arguments: [path])
                let best = rows.max { a, b in
                    BrainSearch.similarity(qVec, a["vector"]) < BrainSearch.similarity(qVec, b["vector"])
                }
                if let best { out.append((path: path, title: best["title"], text: best["text"])) }
            }
            return out
        }) ?? []
    }

    static func similarity(_ q: [Float]?, _ data: Data?) -> Float {
        guard let q, let data else { return 0 }
        return Embeddings.cosine(q, Embeddings.floats(data))
    }

    /// Builds a safe FTS5 query: each word as a prefix term, OR-ed. Nil if nothing usable.
    static func ftsPattern(_ query: String) -> String? {
        let words = query.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 && !stopwords.contains($0) }
        guard !words.isEmpty else { return nil }
        return words.prefix(8).map { "\"\($0)\"*" }.joined(separator: " OR ")
    }

    static let stopwords: Set<String> = ["the", "a", "an", "is", "are", "was", "what", "when", "where", "who", "how", "do", "did", "i", "my", "me", "to", "of", "in", "on", "for", "and", "or", "it", "about", "with", "that", "this", "you", "your", "have", "has"]

    static func recencyBoost(modified: Double?, now: Date) -> Double {
        guard let modified else { return 0 }
        let days = max(0, now.timeIntervalSince1970 - modified) / 86_400
        return 0.15 * exp(-days / 30)
    }
}
