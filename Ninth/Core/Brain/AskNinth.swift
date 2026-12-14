import Foundation
import Observation

/// Ask Ninth: chat with the local model, grounded in the vault (RAG) with citations.
/// Without a downloaded model it still answers with the best-matching notes.
@MainActor
@Observable
final class AskNinth {
    struct Message: Identifiable, Equatable {
        enum Role: Equatable { case user, ninth }
        var id = UUID()
        var role: Role
        var text: String
        var sources: [Source] = []
        var isStreaming = false
    }

    struct Source: Identifiable, Equatable, Hashable {
        var number: Int
        var path: String
        var title: String
        var id: Int { number }
    }

    private(set) var messages: [Message] = []
    private(set) var isThinking = false
    private var task: Task<Void, Never>?

    private let models: ModelManager
    private let search: BrainSearch
    private let vault: VaultStore

    init(models: ModelManager, search: BrainSearch, vault: VaultStore) {
        self.models = models
        self.search = search
        self.vault = vault
    }

    func clear() {
        task?.cancel()
        messages = []
    }

    func stop() { task?.cancel() }

    func ask(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !isThinking else { return }
        messages.append(Message(role: .user, text: q))
        messages.append(Message(role: .ninth, text: "", isStreaming: true))
        let index = messages.count - 1
        isThinking = true

        task = Task { [weak self] in
            guard let self else { return }
            defer { self.isThinking = false; if index < self.messages.count { self.messages[index].isStreaming = false } }

            let passages = await self.search.retrieve(q, k: 4)
            let sources = passages.enumerated().map { Source(number: $0.offset + 1, path: $0.element.path, title: $0.element.title) }
            self.messages[index].sources = sources

            guard await self.models.ensureLoaded() else {
                self.messages[index].text = AskNinth.offlineAnswer(question: q, passages: passages, hasModel: self.models.hasModel)
                return
            }

            let io = self.vault.io
            let system = await PromptLibrary.load("ask", vault: io)
            let profile = await PromptLibrary.profile(vault: io)
            let today = NoteDate.format(Date(), includeTime: true)
            let messages = AskNinth.buildMessages(system: system, profile: profile, today: today,
                                                  passages: passages, history: Array(self.messages.dropLast(2).suffix(4)), question: q)
            var options = GenerationOptions()
            options.maxTokens = 320
            options.temperature = 0.5
            do {
                for try await event in self.models.engine.generate(messages: messages, options: options) {
                    if case .token(let t) = event, index < self.messages.count {
                        self.messages[index].text += t
                    }
                }
                Log.info("Ask Ninth answered with \(passages.count) source(s)", category: "brain")
            } catch is CancellationError {
                self.messages[index].text += " …(stopped)"
            } catch {
                self.messages[index].text = "Something went wrong while thinking: \(error.localizedDescription)"
            }
        }
    }

    // MARK: Pure (tested)

    nonisolated static func buildMessages(system: String, profile: String, today: String,
                              passages: [(path: String, title: String, text: String)],
                              history: [Message], question: String) -> [ChatMessage] {
        var sys = system.trimmingCharacters(in: .whitespacesAndNewlines)
        sys += "\n\nToday is \(today) (Malaysia time)."
        if !profile.isEmpty { sys += "\n\nAbout Nines and how you talk:\n\(profile)" }
        if passages.isEmpty {
            sys += "\n\nNotes: (none matched — say you're not sure)"
        } else {
            sys += "\n\nNotes:"
            for (i, p) in passages.enumerated() {
                sys += "\n[\(i + 1)] \(p.title) (\(p.path)): \(p.text.prefix(500))"
            }
        }
        var out = [ChatMessage(role: .system, content: sys)]
        for m in history where !m.text.isEmpty {
            out.append(ChatMessage(role: m.role == .user ? .user : .assistant, content: String(m.text.prefix(400))))
        }
        out.append(ChatMessage(role: .user, content: question))
        return out
    }

    nonisolated static func offlineAnswer(question: String, passages: [(path: String, title: String, text: String)], hasModel: Bool) -> String {
        var s = hasModel
            ? "My brain's switched off right now (AI is turned off or couldn't load), but here's what I found:"
            : "I can't think properly until you download my brain in AI Lab (Settings › AI Lab), but here's what I found in your notes:"
        if passages.isEmpty {
            s += "\n\nNothing matching \"\(question)\" yet. Capture it and I'll remember."
        } else {
            for (i, p) in passages.enumerated() {
                s += "\n\n[\(i + 1)] \(p.title): \(p.text.prefix(180))"
            }
        }
        return s
    }
}
