import Foundation

/// A Markdown note with optional YAML frontmatter, edited round-trip safely:
/// only the keys Ninth sets are rewritten; every other line (comments, lists,
/// keys Ninth doesn't know, the whole body) is kept byte-for-byte.
///
/// Supported frontmatter: the common Obsidian subset. `key: value` scalars, and
/// multi-line values (block lists `- x`, nested/indented lines) kept as raw text.
struct MarkdownNote: Sendable, Equatable {
    /// One frontmatter entry: the key (nil for comments/blank lines) and its raw lines.
    struct Entry: Sendable, Equatable {
        var key: String?
        var lines: [String]
    }

    var entries: [Entry]
    /// True if the source had a frontmatter block (even an empty one).
    var hasFrontmatter: Bool
    var body: String

    init(body: String = "", frontmatter: [(String, String)] = []) {
        self.entries = []
        self.hasFrontmatter = !frontmatter.isEmpty
        self.body = body
        for (k, v) in frontmatter { self[k] = v }
    }

    // MARK: Parsing

    init(parsing text: String) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else {
            self.entries = []
            self.hasFrontmatter = false
            self.body = normalized
            return
        }
        let afterOpen = normalized.dropFirst(4)
        var lines = afterOpen.components(separatedBy: "\n")
        guard let close = lines.firstIndex(where: { $0 == "---" || $0 == "..." }) else {
            // Unterminated: treat the whole thing as body, never guess.
            self.entries = []
            self.hasFrontmatter = false
            self.body = normalized
            return
        }
        let fmLines = Array(lines[..<close])
        lines.removeSubrange(...close)
        self.body = lines.joined(separator: "\n")
        self.hasFrontmatter = true
        self.entries = MarkdownNote.group(fmLines)
    }

    private static func group(_ lines: [String]) -> [Entry] {
        var out: [Entry] = []
        for line in lines {
            if let key = topLevelKey(line) {
                out.append(Entry(key: key, lines: [line]))
            } else if !out.isEmpty, out[out.count - 1].key != nil, isContinuation(line) {
                out[out.count - 1].lines.append(line)
            } else {
                out.append(Entry(key: nil, lines: [line]))
            }
        }
        return out
    }

    /// `key: ...` at column 0 (not a comment, not a list item).
    static func topLevelKey(_ line: String) -> String? {
        guard let first = line.first, first != " ", first != "\t", first != "#", first != "-" else { return nil }
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let after = line.index(after: colon)
        guard after == line.endIndex || line[after] == " " else { return nil }
        let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
        return key.isEmpty ? nil : key
    }

    private static func isContinuation(_ line: String) -> Bool {
        line.hasPrefix(" ") || line.hasPrefix("\t") || line.hasPrefix("- ") || line == "-"
    }

    // MARK: Access

    var keys: [String] { entries.compactMap(\.key) }

    /// Scalar value of a key (quotes removed). Multi-line values return nil; use `list(_:)`.
    subscript(key: String) -> String? {
        get {
            guard let entry = entries.first(where: { $0.key == key }), entry.lines.count == 1 else { return nil }
            let line = entry.lines[0]
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let raw = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            return raw.isEmpty ? nil : MarkdownNote.unquote(raw)
        }
        set {
            if let newValue {
                let line = "\(key): \(MarkdownNote.quoteIfNeeded(newValue))"
                if let i = entries.firstIndex(where: { $0.key == key }) {
                    entries[i] = Entry(key: key, lines: [line])
                } else {
                    entries.append(Entry(key: key, lines: [line]))
                }
                hasFrontmatter = true
            } else {
                entries.removeAll { $0.key == key }
            }
        }
    }

    /// Block list (`key:` followed by `- a` lines) or inline list (`key: [a, b]`).
    func list(_ key: String) -> [String] {
        guard let entry = entries.first(where: { $0.key == key }) else { return [] }
        if entry.lines.count == 1 {
            guard let v = self[key] else { return [] }
            if v.hasPrefix("[") && v.hasSuffix("]") {
                return v.dropFirst().dropLast().split(separator: ",")
                    .map { MarkdownNote.unquote($0.trimmingCharacters(in: .whitespaces)) }
                    .filter { !$0.isEmpty }
            }
            return [v]
        }
        return entry.lines.dropFirst().compactMap { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("- ") else { return nil }
            return MarkdownNote.unquote(String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces))
        }
    }

    mutating func setList(_ key: String, _ values: [String]) {
        let lines = ["\(key):"] + values.map { "  - \(MarkdownNote.quoteIfNeeded($0))" }
        if let i = entries.firstIndex(where: { $0.key == key }) {
            entries[i] = Entry(key: key, lines: lines)
        } else {
            entries.append(Entry(key: key, lines: lines))
        }
        hasFrontmatter = true
    }

    // MARK: Serializing

    func serialized() -> String {
        guard hasFrontmatter else { return body }
        let fm = entries.flatMap(\.lines).joined(separator: "\n")
        return "---\n" + (fm.isEmpty ? "" : fm + "\n") + "---\n" + body
    }

    // MARK: YAML scalar quoting

    static func unquote(_ raw: String) -> String {
        if raw.count >= 2, raw.hasPrefix("\""), raw.hasSuffix("\"") {
            var s = String(raw.dropFirst().dropLast())
            s = s.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
            return s
        }
        if raw.count >= 2, raw.hasPrefix("'"), raw.hasSuffix("'") {
            return String(raw.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        return raw
    }

    static func quoteIfNeeded(_ value: String) -> String {
        let special: Set<Character> = [":", "#", "[", "]", "{", "}", ",", "&", "*", "!", "|", ">", "'", "\"", "%", "@", "`"]
        let needs = value.isEmpty
            || value.first == " " || value.last == " "
            || value.first == "-" || value.first == "?"
            || value.contains(": ") || value.contains(" #")
            || value.contains("\n")
            || (value.first.map { special.contains($0) } ?? false)
            || ["true", "false", "yes", "no", "null", "~"].contains(value.lowercased())
        guard needs else { return value }
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }
}

/// Dates in frontmatter: `2026-12-14` (all-day) or `2026-12-14T17:00` (local, Malaysia time).
enum NoteDate {
    static let timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur") ?? .current

    static func format(_ date: Date, includeTime: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = includeTime ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func parse(_ string: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
            f.dateFormat = format
            if let d = f.date(from: string) { return d }
        }
        return ISO8601DateFormatter().date(from: string)
    }

    static func hasTime(_ string: String) -> Bool { string.contains("T") || string.contains(" ") }
}
