import Foundation
import Observation

/// An open task / deadline / event found in the vault.
struct VaultItem: Identifiable, Sendable, Hashable {
    var id: String          // ninth_id, or the path when a hand-written note has none
    var path: String
    var kind: CaptureKind
    var title: String
    var due: Date?
    var dueHasTime: Bool
    var subject: String?
    var status: String
    var source: String?

    var isOpen: Bool { status != "done" && status != "cancelled" }
}

/// Phase 1 index: scans the item folders' frontmatter. (A GRDB/SQLite index of the whole
/// vault replaces this later in Phase 1; the vault stays the source of truth.)
@MainActor
@Observable
final class ItemIndex {
    private(set) var items: [VaultItem] = []
    private(set) var inbox: [InboxEntry] = []
    private(set) var lastScan: Date?

    struct InboxEntry: Identifiable, Hashable, Sendable {
        var id: Int { lineNumber }
        var lineNumber: Int
        var text: String
    }

    static let folders = ["Tasks", "Uni/Deadlines", "Events"]

    var openItems: [VaultItem] { items.filter(\.isOpen) }

    /// Open items with a due date from now on (plus overdue ones), soonest first.
    func dueSoon(within days: Int = 14, now: Date = Date()) -> [VaultItem] {
        let horizon = now.addingTimeInterval(Double(days) * 86_400)
        return openItems
            .filter { ($0.due ?? .distantFuture) <= horizon }
            .sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
    }

    var hasDeadlineSoon: Bool {
        dueSoon(within: 2).contains { $0.kind == .deadline }
    }

    func refresh(vault: VaultStore) async {
        let io = vault.io
        var found: [VaultItem] = []
        for folder in Self.folders {
            for path in await io.markdownFiles(in: folder) {
                guard let note = try? await io.readNote(path) else { continue }
                if let item = Self.item(from: note, path: path) { found.append(item) }
            }
        }
        items = found
        inbox = await Self.loadInbox(io: io)
        lastScan = Date()
        Log.debug("Indexed \(found.count) items, \(inbox.count) inbox entries", category: "index")
    }

    nonisolated static func item(from note: MarkdownNote, path: String) -> VaultItem? {
        let kind = note["type"].flatMap(CaptureKind.init(rawValue:)) ?? {
            if path.hasPrefix("Uni/Deadlines") { return .deadline }
            if path.hasPrefix("Events") { return .event }
            return .task
        }()
        let dueRaw = note["due"]
        let title = note.body.split(separator: "\n").first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) }
            ?? ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        return VaultItem(
            id: note["ninth_id"] ?? path,
            path: path,
            kind: kind,
            title: title,
            due: dueRaw.flatMap(NoteDate.parse),
            dueHasTime: dueRaw.map(NoteDate.hasTime) ?? false,
            subject: note["subject"],
            status: note["status"] ?? "open",
            source: note["source"]
        )
    }

    /// Unticked `- [ ]` lines in Ninth/Inbox.md.
    static func loadInbox(io: VaultIO) async -> [InboxEntry] {
        guard let text = try? await io.readText("Ninth/Inbox.md") else { return [] }
        return parseInbox(text)
    }

    nonisolated static func parseInbox(_ text: String) -> [InboxEntry] {
        text.components(separatedBy: "\n").enumerated().compactMap { i, line in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("- [ ] ") else { return nil }
            return InboxEntry(lineNumber: i, text: String(t.dropFirst(6)))
        }
    }

    /// Ticks an inbox line (`- [ ]` → `- [x]`), touching nothing else in the file.
    func tickInbox(_ entry: InboxEntry, vault: VaultStore) async {
        let io = vault.io
        guard var lines = try? await io.readText("Ninth/Inbox.md").components(separatedBy: "\n"),
              entry.lineNumber < lines.count, lines[entry.lineNumber].contains("- [ ] ") else { return }
        if let r = lines[entry.lineNumber].range(of: "- [ ] ") {
            lines[entry.lineNumber].replaceSubrange(r, with: "- [x] ")
        }
        try? await io.writeText(lines.joined(separator: "\n"), to: "Ninth/Inbox.md")
        inbox = await Self.loadInbox(io: io)
    }

    func markDone(_ item: VaultItem, vault: VaultStore) async {
        do {
            try await vault.io.updateFrontmatter(item.path, ["status": "done", "done": NoteDate.format(Date(), includeTime: true)])
            await ReminderScheduler.cancel(id: item.id)
            await refresh(vault: vault)
        } catch {
            Log.error("Couldn't mark done: \(error.localizedDescription)", category: "index")
        }
    }
}
