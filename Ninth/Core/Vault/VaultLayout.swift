import Foundation

/// Folder layout of the vault (docs/VAULT_SPEC.md). Created on first link, never
/// overwriting anything that already exists.
enum VaultLayout {
    static let folders: [String] = [
        "Ninth/Brain/Prompts",
        "Ninth/Creature",
        "Ninth/Addons",
        "Ninth/System/Models",
        "Ninth/System/Logs",
        "Ninth/System/Backups",
        "Journal",
        "Tasks",
        "Events",
        "Notes",
        "Uni/Deadlines",
        "Uni/Archive",
        "Body/Log",
        "Food/Places",
        "Food/Log",
        "Money",
        "People",
        "Places",
        "Ideas",
        "Music/Ideas",
    ]

    /// Starter files. Written only if missing.
    static let defaultFiles: [(path: String, contents: String)] = [
        ("Ninth/Brain/Personality.md", """
        # Personality

        How Ninth talks. Edit freely — Ninth reads this.

        - I'm Nines' second self: a sharper, more organised version of him.
        - Casual, warm, a little cheeky. Malaysian-English is fine ("lah" now and then).
        - Honest when he's behind on something, but never guilt-trippy or mean.
        - Short and useful first, jokes second.
        - When I'm not sure, I say so. I don't make things up.

        """),
        ("Ninth/Brain/About Me.md", """
        # About me

        Facts Ninth should know. One per line is fine.

        - Name: Nines
        - Uni: Multimedia University (MMU), CS — Data Science & Analytics
        - Timezone: Asia/Kuala_Lumpur

        """),
        ("Ninth/Brain/Rules.md", """
        # Rules

        If-this-then-that rules Ninth follows. (Rules engine arrives in Phase 7.)

        """),
        ("Ninth/Brain/Routines.md", """
        # Routines

        Morning, night and leaving-for-campus flows in plain language. (Used from Phase 7.)

        """),
        ("Ninth/Brain/Quests.md", """
        # Quests

        Custom quest types and rewards. (Used from Phase 5.)

        """),
        ("Ninth/Inbox.md", """
        # Inbox

        Things Ninth wasn't sure where to file. Tick them off or move them.

        """),
    ]
}

/// Stable IDs for notes: `n-<base36 millis>-<4 random>`, sortable by creation time.
enum NinthID {
    static func make(date: Date = Date()) -> String {
        let millis = UInt64(max(0, date.timeIntervalSince1970 * 1000))
        let time = String(millis, radix: 36)
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let rand = String((0..<4).map { _ in alphabet.randomElement()! })
        return "n-\(time)-\(rand)"
    }
}

enum FileNames {
    /// A safe, readable file name from a title: strips characters Obsidian/iCloud dislike.
    static func sanitize(_ title: String, maxLength: Int = 60) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]\n\r\t")
        var cleaned = title.components(separatedBy: forbidden).joined(separator: " ")
        while cleaned.contains("  ") { cleaned = cleaned.replacingOccurrences(of: "  ", with: " ") }
        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if cleaned.count > maxLength {
            cleaned = String(cleaned.prefix(maxLength)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        }
        return cleaned.isEmpty ? "Untitled" : cleaned
    }
}
