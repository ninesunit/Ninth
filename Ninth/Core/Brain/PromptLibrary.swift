import Foundation

/// System prompts live in Resources/prompts/*.md and can be overridden by dropping a file
/// with the same name into the vault's Ninth/Brain/Prompts/ (CLAUDE.md §10).
enum PromptLibrary {
    static func load(_ name: String, vault: VaultIO?) async -> String {
        if let vault, let custom = try? await vault.readText("Ninth/Brain/Prompts/\(name).md"),
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return custom
        }
        return bundled(name)
    }

    static func bundled(_ name: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    /// Personality + About Me from the vault, trimmed to keep small-model prompts tight.
    static func profile(vault: VaultIO) async -> String {
        var parts: [String] = []
        if let p = try? await vault.readText("Ninth/Brain/Personality.md") { parts.append(NoteIndexer.plainText(p)) }
        if let a = try? await vault.readText("Ninth/Brain/About Me.md") { parts.append(NoteIndexer.plainText(a)) }
        return String(parts.joined(separator: "\n").prefix(900))
    }
}
