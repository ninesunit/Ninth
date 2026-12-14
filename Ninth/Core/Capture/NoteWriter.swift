import Foundation

/// Turns a confirmed `CaptureDraft` into vault content (docs/VAULT_SPEC.md).
/// Pure: returns what to write; `CaptureService` does the IO.
enum NoteWriter {
    enum Output: Equatable {
        /// A new note in `folder`, named after `title`.
        case newNote(folder: String, title: String, note: MarkdownNote)
        /// A line/section appended to a shared file (journal, monthly spend log, inbox).
        case append(path: String, text: String, header: String)
    }

    static func folder(for kind: CaptureKind) -> String {
        switch kind {
        case .task: "Tasks"
        case .deadline: "Uni/Deadlines"
        case .event: "Events"
        case .note: "Notes"
        case .idea: "Ideas"
        case .songIdea: "Music/Ideas"
        case .place: "Food/Places"
        case .person: "People"
        case .workout: "Body/Log"
        case .food: "Food/Log"
        case .expense: "Money"
        case .journal: "Journal"
        }
    }

    static func output(for draft: CaptureDraft, id: String, now: Date = Date()) -> Output {
        let created = NoteDate.format(now, includeTime: true)
        let day = NoteDate.format(now, includeTime: false)
        let time = String(created.suffix(5))

        switch draft.kind {
        case .expense:
            let month = String(day.prefix(7))
            let amount = draft.amount.map { "RM\(NSDecimalNumber(decimal: $0).stringValue)" } ?? "RM?"
            return .append(
                path: "Money/\(month).md",
                text: "- \(day) \(time) · \(amount) · \(draft.title) <!-- \(id) -->\n",
                header: "---\ntype: spend_log\nmonth: \(month)\n---\n# Spending \(month)\n\n"
            )
        case .journal:
            return .append(
                path: "Journal/\(day).md",
                text: "\n## \(time)\n\(draft.text)\n",
                header: "---\ntype: journal\ndate: \(day)\n---\n# \(day)\n"
            )
        default:
            var note = MarkdownNote()
            note["ninth_id"] = id
            note["type"] = draft.kind.rawValue
            note["created"] = created
            note["updated"] = created
            if draft.kind.usesDue {
                note["status"] = "open"
                if let due = draft.due {
                    note["due"] = NoteDate.format(due, includeTime: draft.dueHasTime)
                }
            }
            if let subject = draft.subject, draft.kind == .deadline || draft.kind == .task || draft.kind == .event {
                note["subject"] = subject
            }
            if !draft.people.isEmpty {
                note.setList("people", draft.people.map { "[[\($0)]]" })
            }
            note["source"] = "capture"
            var body = "# \(draft.title)\n\n"
            if draft.text != draft.title {
                body += "\(draft.text)\n"
            }
            note.body = body
            return .newNote(folder: folder(for: draft.kind), title: draft.title, note: note)
        }
    }

    /// Inbox line for low-confidence captures (also written when the note was filed).
    static func inboxLine(for draft: CaptureDraft, filedAt path: String?, now: Date = Date()) -> String {
        let stamp = NoteDate.format(now, includeTime: true).replacingOccurrences(of: "T", with: " ")
        let link = path.map { " → [[\(($0 as NSString).deletingPathExtension)]]" } ?? ""
        return "- [ ] \(draft.text) _(\(stamp), guessed \(draft.kind.label.lowercased()))_\(link)\n"
    }
}
