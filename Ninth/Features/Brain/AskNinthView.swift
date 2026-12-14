import SwiftUI

/// Chat with Ninth (local model + your notes, with citations).
struct AskNinthView: View {
    @Environment(AppContainer.self) private var container
    @State private var text = ""
    @FocusState private var focused: Bool

    private let suggestions = ["What's due this week?", "What did I eat last weekend?", "Summarise my DSA notes", "When did I last go jogging?"]

    var body: some View {
        let ask = container.ask
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if ask.messages.isEmpty {
                            VStack(spacing: 12) {
                                AnySpriteView(sprite: container.creature.spriteCode, size: 96)
                                Text("Ask me anything about your life. I'll answer from your notes and tell you where I found it.")
                                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                if !container.models.hasModel {
                                    NavigationLink("Download my brain first (AI Lab)") { ModelLabView() }
                                        .font(.footnote.weight(.semibold))
                                }
                                ForEach(suggestions, id: \.self) { s in
                                    Button(s) { send(s) }
                                        .buttonStyle(.bordered)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                        }
                        ForEach(ask.messages) { m in
                            ChatBubble(message: m).id(m.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: ask.messages.last?.text) { _, _ in
                    if let id = ask.messages.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
            HStack(spacing: 8) {
                TextField("Ask Nyx…", text: $text, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.cardBackground))
                    .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
                if ask.isThinking {
                    Button { ask.stop() } label: { Image(systemName: "stop.circle.fill").font(.title) }
                        .accessibilityLabel("Stop")
                } else {
                    Button { send(text) } label: { Image(systemName: "arrow.up.circle.fill").font(.title) }
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel("Send")
                }
            }
            .padding()
            .background(.bar)
        }
        .background(Theme.background)
        .navigationTitle("Ask Nyx")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !ask.messages.isEmpty {
                Button("New chat") { ask.clear() }
            }
        }
    }

    private func send(_ q: String) {
        container.ask.ask(q)
        text = ""
        container.creature.award([.bond: 1], reason: "asked Nyx")
        guard container.voice.speakAnswers else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            while container.ask.isThinking { try? await Task.sleep(for: .milliseconds(200)) }
            if let answer = container.ask.messages.last?.text, !answer.isEmpty { container.voice.speak(answer) }
        }
    }
}

struct ChatBubble: View {
    var message: AskNinth.Message

    var body: some View {
        let isUser = message.role == .user
        VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
            Group {
                if message.text.isEmpty && message.isStreaming {
                    HStack(spacing: 6) { ProgressView(); Text("Thinking…").foregroundStyle(.secondary) }
                } else {
                    Text(message.text).textSelection(.enabled)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(isUser ? Theme.accent.opacity(0.85) : Theme.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.outline.opacity(isUser ? 0 : 1), lineWidth: 1.5))
            .foregroundStyle(isUser ? .white : .primary)
            if !message.sources.isEmpty && !message.isStreaming {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(message.sources) { s in
                        NavigationLink { NoteView(path: s.path) } label: {
                            Label("[\(s.number)] \(s.title)", systemImage: "doc.text").font(.caption)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }
}
