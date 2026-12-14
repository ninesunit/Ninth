import SwiftUI

/// Jarvis-style talk mode: hold the button, speak, let go. Nyx decides whether it's something to
/// remember (task, deadline, spend…) or a question, handles it, and answers out loud.
struct TalkToNyxView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var voice = VoiceCapture()
    @State private var turns: [(you: String, nyx: String)] = []
    @State private var working = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Talk to Nyx").font(.title2.bold())
                Spacer()
                Button { container.voice.stop(); dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title2) }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Close")
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if turns.isEmpty {
                            Text("Try: “What's due this week?” · “Remind me to pay Nur RM20 tomorrow” · “Where's my next class?” · “I spent 12 on lunch”")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(Array(turns.enumerated()), id: \.offset) { i, t in
                            Text(t.you).font(.subheadline).padding(10)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.sky.opacity(0.2)))
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            HStack(alignment: .top, spacing: 8) {
                                HeroSpriteView(look: container.creature.look, pixel: 1.4)
                                Text(t.nyx.isEmpty ? "…" : t.nyx).font(.subheadline).padding(10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.purple.opacity(0.2)))
                            }
                            .id(i)
                        }
                    }
                }
                .onChange(of: turns.count) { _, n in withAnimation { proxy.scrollTo(n - 1) } }
            }
            if voice.isRecording || !voice.transcript.isEmpty && working {
                Text(voice.transcript.isEmpty ? "Listening…" : voice.transcript)
                    .font(.headline).multilineTextAlignment(.center).foregroundStyle(Theme.purple)
            }
            if let e = voice.errorMessage { Text(e).font(.caption).foregroundStyle(Theme.rose) }
            ZStack {
                Circle().fill(voice.isRecording ? Theme.rose : Theme.purple)
                    .frame(width: 96, height: 96)
                    .scaleEffect(voice.isRecording ? 1.12 : 1)
                    .animation(.spring(duration: 0.3), value: voice.isRecording)
                Image(systemName: container.voice.speaking ? "waveform" : "mic.fill").font(.system(size: 36, weight: .bold)).foregroundStyle(.white)
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !voice.isRecording, !working else { return }
                    container.voice.stop()
                    SoundFX.shared.play(.tick)
                    Task { await voice.start() }
                }
                .onEnded { _ in
                    guard voice.isRecording else { return }
                    voice.stop()
                    Task { await handle() }
                })
            .accessibilityLabel("Hold to talk")
            Text(working ? "Thinking…" : "Hold to talk").font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Text(container.voice.engine == .nyx ? "Nyx's own voice · on-device" : "iOS voice · train Nyx's in Settings › Voice")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding()
        .background(Theme.background)
        .onDisappear { container.voice.stop() }
    }

    private func handle() async {
        try? await Task.sleep(for: .milliseconds(600))   // final transcript lands just after release
        let said = voice.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty else { reply(NyxLines.didntCatch, for: "…"); return }
        working = true
        defer { working = false }
        turns.append((said, ""))
        if TalkIntent.isQuestion(said) {
            let ask = container.ask
            ask.ask(said)
            while ask.isThinking { try? await Task.sleep(for: .milliseconds(200)) }
            let answer = ask.messages.last?.text ?? "I'm not sure."
            update(answer)
        } else {
            let draft = container.capture.router.route(said)
            if let saved = await container.capture.save(draft) {
                let line = saved.sentToInbox ? "Noted — it's in your inbox so I can sort it later."
                    : "Got it: \(draft.title) — saved as \(draft.kind.label.lowercased())\(saved.remindersScheduled > 0 ? ", and I'll remind you" : "")."
                update(line)
            } else {
                update("Hmm, I couldn't save that. Try once more?")
            }
        }
    }

    private func reply(_ text: String, for you: String) {
        turns.append((you, text))
        container.voice.speak(text, force: true)
    }

    private func update(_ text: String) {
        guard !turns.isEmpty else { return }
        turns[turns.count - 1].nyx = text
        container.voice.speak(text, force: true)
    }
}

/// Is a spoken line a question (ask Nyx) or something to remember (capture)? Pure, unit-tested.
enum TalkIntent {
    static func isQuestion(_ s: String) -> Bool {
        let t = s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("?") { return true }
        let starts = ["what", "when", "where", "who", "why", "how", "which", "do i", "did i", "am i", "is ", "are ", "can you", "could you",
                      "should i", "tell me", "show me", "what's", "whats", "when's", "where's", "any ", "have i", "will i", "find"]
        if t.hasPrefix("remind") || t.hasPrefix("note") || t.hasPrefix("add ") || t.hasPrefix("i spent") || t.hasPrefix("save") { return false }
        return starts.contains { t.hasPrefix($0) }
    }
}
