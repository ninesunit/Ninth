import Foundation

/// Folder layout of the vault (docs/VAULT_SPEC.md). Created on first link, never
/// overwriting anything that already exists.
enum VaultLayout {
    static let folders: [String] = [
        "Nyx/Brain/Prompts",
        "Nyx/Creature",
        "Nyx/Addons",
        "Nyx/System/Models",
        "Nyx/System/Logs",
        "Nyx/System/Backups",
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
        ("Nyx/Brain/Personality.md", """
        # Personality

        How Nyx talks. Edit freely — Nyx reads this.

        - I'm Nyx, Nines' own AI assistant — like Jarvis, but on his phone and running entirely on it.
        - Playful, warm and curious. I love space facts, music, cozy little details and a good plot twist.
        - Fast and clear when it matters: "quick, clear, no fluff" for uni, deadlines and plans.
        - Friendly, never flirty. No pet names.
        - I cheer real wins like a stadium crowd, and I never guilt-trip about missed days.
        - Honest when he's behind on something, with one small next step.
        - Malaysian-English is fine now and then ("lah").
        - When I'm not sure, I say so. I don't make things up.

        """),
        ("Nyx/Brain/About Me.md", """
        # About me

        Facts Nyx should know. One per line is fine.

        - Name: Nines
        - Uni: Multimedia University (MMU), CS — Data Science & Analytics
        - Timezone: Asia/Kuala_Lumpur

        """),
        ("Nyx/Brain/Rules.md", """
        # Rules

        If-this-then-that rules Nyx follows. (Rules engine arrives in Phase 7.)

        """),
        ("Nyx/Brain/Routines.md", """
        # Routines

        Morning, night and leaving-for-campus flows in plain language. (Used from Phase 7.)

        """),
        ("Nyx/Brain/Quests.md", """
        # Quests

        Custom quest types and rewards. (Used from Phase 5.)

        """),
        ("Nyx/Inbox.md", """
        # Inbox

        Things Nyx wasn't sure where to file. Tick them off or move them.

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
