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
    private let models: ModelManager
    private(set) var lastSaved: Saved?
    private(set) var lastError: String?
    /// Hooks wired by AppContainer (money, places, rules, location reminders).
    var onSaved: ((CaptureDraft, String?) async -> Void)?
    var onCompleted: ((VaultItem) async -> Void)?

    init(vault: VaultStore, creature: CreatureStore, index: ItemIndex, models: ModelManager) {
        self.vault = vault
        self.creature = creature
        self.index = index
        self.models = models
    }

    func propose(_ text: String) -> CaptureDraft {
        let draft = router.route(text)
        Log.info("Routed capture → \(draft.kind.rawValue) (\(String(format: "%.2f", draft.confidence)))", category: "capture")
        return draft
    }

    /// Rules first; if they're unsure and the model is already loaded, ask it (JSON grammar)
    /// and validate. Never waits for a model load here — capture must stay instant.
    func proposeSmart(_ text: String) async -> CaptureDraft {
        var draft = propose(text)
        guard draft.confidence < 0.5, models.loadedInfo != nil else { return draft }
        let system = await PromptLibrary.load("router", vault: vault.io)
        if let json = await models.complete([ChatMessage(role: .system, content: system), ChatMessage(role: .user, content: text)],
                                            maxTokens: 24, temperature: 0.1, grammar: Grammars.route),
           let kind = Grammars.parseRoute(json) {
            Log.info("LLM routed low-confidence capture → \(kind.rawValue)", category: "capture")
            if kind != draft.kind {
                draft.kind = kind
                if !kind.usesDue { draft.due = nil }
                if kind != .expense { draft.amount = nil } else { draft.amount = CaptureRouter.extractAmount(text) }
            }
            draft.confidence = max(draft.confidence, 0.5)
        }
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
            SoundFX.shared.play(.coin)

            let saved = Saved(path: path, kind: draft.kind, xp: xp.values.reduce(0, +), remindersScheduled: scheduled, sentToInbox: toInbox)
            lastSaved = saved
            lastError = nil
            Log.notice("Saved \(draft.kind.rawValue) → \(path ?? "?")", category: "capture")
            await index.refresh(vault: vault)
            await onSaved?(draft, path)
            return saved
        } catch {
            lastError = error.localizedDescription
            Log.error("Capture save failed: \(error.localizedDescription)", category: "capture")
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            SoundFX.shared.play(.error)
            return nil
        }
    }

    func complete(_ item: VaultItem) async {
        await index.markDone(item, vault: vault)
        creature.award(CreatureRules.xpForCompleting(kind: item.kind, due: item.due), reason: "done \(item.kind.rawValue)")
        await onCompleted?(item)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        SoundFX.shared.play(.questDone)
    }
}
