import Foundation
import Observation
import UIKit

/// The capture loop: text → router → (confirm card) → vault note + reminders + XP.
@MainActor
@Observable
final class CaptureService {
    struct Saved: Equatable {
        var path: String?
        var kind: CaptureKind
        var xp: Int
        var remindersScheduled: Int
        var sentToInbox: Bool
    }

    let router = CaptureRouter()
    private let vault: VaultStore
    private let creature: CreatureStore
    private let index: ItemIndex
    private(set) var lastSaved: Saved?
    private(set) var lastError: String?

    init(vault: VaultStore, creature: CreatureStore, index: ItemIndex) {
        self.vault = vault
        self.creature = creature
        self.index = index
    }

    func propose(_ text: String) -> CaptureDraft {
        let draft = router.route(text)
        Log.info("Routed capture → \(draft.kind.rawValue) (\(String(format: "%.2f", draft.confidence)))", category: "capture")
        return draft
    }

    @discardableResult
    func save(_ draft: CaptureDraft) async -> Saved? {
        let id = NinthID.make()
        let io = vault.io
        var path: String?
        do {
            switch NoteWriter.output(for: draft, id: id) {
            case .newNote(let folder, let title, let note):
                path = try await io.createNote(note, folder: folder, title: title)
            case .append(let p, let text, let header):
                try await io.append(text, to: p, header: header)
                path = p
            }
            let toInbox = draft.confidence < CaptureRouter.inboxThreshold
            if toInbox {
                try await io.append(NoteWriter.inboxLine(for: draft, filedAt: path), to: "Ninth/Inbox.md", header: "# Inbox\n\n")
            }

            var scheduled = 0
            if draft.kind.usesDue, let due = draft.due {
                let reminders = ReminderPlanner.plan(kind: draft.kind, title: draft.title, due: due, hasTime: draft.dueHasTime)
                if !reminders.isEmpty, await ReminderScheduler.ensurePermission() {
                    await ReminderScheduler.schedule(id: id, reminders: reminders)
                    scheduled = reminders.count
                }
            }

            let xp = CreatureRules.xp(for: draft.kind)
            creature.award(xp, reason: "capture \(draft.kind.rawValue)", isCapture: true)
            UINotificationFeedbackGenerator().notificationOccurred(.success)

            let saved = Saved(path: path, kind: draft.kind, xp: xp.values.reduce(0, +), remindersScheduled: scheduled, sentToInbox: toInbox)
            lastSaved = saved
            lastError = nil
            Log.notice("Saved \(draft.kind.rawValue) → \(path ?? "?")", category: "capture")
            await index.refresh(vault: vault)
            return saved
        } catch {
            lastError = error.localizedDescription
            Log.error("Capture save failed: \(error.localizedDescription)", category: "capture")
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return nil
        }
    }

    func complete(_ item: VaultItem) async {
        await index.markDone(item, vault: vault)
        creature.award(CreatureRules.xpForCompleting(kind: item.kind, due: item.due), reason: "done \(item.kind.rawValue)")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
