import Foundation

/// GBNF grammars for structured output from the local model (CLAUDE.md §10), plus parsers
/// that always validate — the model's output is never trusted blindly.
enum Grammars {
    /// {"type": "<one of the capture kinds>"}
    static let route = """
    root ::= "{" ws "\\"type\\"" ws ":" ws kind ws "}"
    kind ::= "\\"task\\"" | "\\"deadline\\"" | "\\"event\\"" | "\\"note\\"" | "\\"idea\\"" | "\\"song_idea\\"" | "\\"place\\"" | "\\"person\\"" | "\\"expense\\"" | "\\"workout\\"" | "\\"food\\"" | "\\"journal\\""
    ws ::= [ \\t\\n]*
    """

    /// [{"q": "...", "a": "..."}, ...]
    static let flashcards = """
    root ::= "[" ws card (ws "," ws card)* ws "]"
    card ::= "{" ws "\\"q\\"" ws ":" ws str ws "," ws "\\"a\\"" ws ":" ws str ws "}"
    str ::= "\\"" ([^"\\\\\\n] | "\\\\" ["\\\\/nt])* "\\""
    ws ::= [ \\t\\n]*
    """

    /// {"trigger": "...", "capture_type": "...", "time": "HH:MM", "action": "...", "text": "..."}
    static let rule = """
    root ::= "{" ws "\\"trigger\\"" ws ":" ws trig ws "," ws "\\"capture_type\\"" ws ":" ws str ws "," ws "\\"time\\"" ws ":" ws str ws "," ws "\\"action\\"" ws ":" ws act ws "," ws "\\"text\\"" ws ":" ws str ws "}"
    trig ::= "\\"capture\\"" | "\\"workout\\"" | "\\"deadline_done\\"" | "\\"daily\\"" | "\\"focus_done\\""
    act ::= "\\"notify\\"" | "\\"say\\"" | "\\"xp\\"" | "\\"task\\""
    str ::= "\\"" ([^"\\\\\\n] | "\\\\" ["\\\\/nt])* "\\""
    ws ::= [ \\t\\n]*
    """

    static func parseRoute(_ json: String) -> CaptureKind? {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let t = obj["type"] as? String else { return nil }
        return CaptureKind(rawValue: t)
    }

    static func parseFlashcards(_ json: String) -> [(String, String)] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { d in
            guard let q = (d["q"] as? String)?.trimmingCharacters(in: .whitespaces), let a = (d["a"] as? String)?.trimmingCharacters(in: .whitespaces),
                  q.count >= 3, a.count >= 1 else { return nil }
            return (q, a)
        }
    }
}
