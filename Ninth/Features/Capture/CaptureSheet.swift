import SwiftUI

/// The core loop UI: say/type anything → Ninth proposes where it goes → one tap to save.
struct CaptureSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    var startWithVoice = false
    var initialText = ""

    @State private var text = ""
    @State private var draft: CaptureDraft?
    @State private var saving = false
    @State private var saved: CaptureService.Saved?
    @State private var voice = VoiceCapture()
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let saved {
                        savedView(saved)
                    } else if let draft {
                        ConfirmCard(draft: Binding(get: { draft }, set: { self.draft = $0 }))
                        Button(saving ? "Saving…" : "Save it") { Task { await save() } }
                            .buttonStyle(PixelButtonStyle())
                            .disabled(saving)
                        Button("Edit text") { self.draft = nil; focused = true }
                            .frame(maxWidth: .infinity)
                    } else {
                        inputView
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Tell Ninth")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { voice.stop(); dismiss() } }
            }
            .onAppear {
                text = initialText
                if startWithVoice { Task { await voice.start() } } else { focused = true }
            }
            .onChange(of: voice.transcript) { _, t in if !t.isEmpty { text = t } }
        }
    }

    private var inputView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Anything: a deadline, a task, a riff idea, what you ate, how you feel…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("e.g. DSA assignment due Friday 5pm", text: $text, axis: .vertical)
                .lineLimit(3...8)
                .focused($focused)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.cardBackground))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
                .submitLabel(.done)

            HStack(spacing: 12) {
                Button {
                    if voice.isRecording { voice.stop() } else { Task { await voice.start() } }
                } label: {
                    Label(voice.isRecording ? "Stop" : "Talk", systemImage: voice.isRecording ? "stop.circle.fill" : "mic.fill")
                }
                .buttonStyle(PixelButtonStyle(fill: voice.isRecording ? Theme.rose : Theme.sky, foreground: Theme.black))

                Button("Next") {
                    voice.stop()
                    Task { draft = await container.capture.proposeSmart(text) }
                }
                .buttonStyle(PixelButtonStyle())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if voice.isRecording {
                Label("Listening… (on-device)", systemImage: "waveform").foregroundStyle(Theme.rose)
            }
            if let err = voice.errorMessage {
                Text(err).font(.footnote).foregroundStyle(.red)
            }
        }
    }

    private func savedView(_ s: CaptureService.Saved) -> some View {
        VStack(spacing: 14) {
            if let state = container.creature.state, let stage = container.creature.currentStage {
                CreatureSpriteView(sprite: stage.sprite, lineColor: Theme.lineColor(container.creature.line?.color ?? ""), size: 96)
                Text("+\(s.xp) XP").font(.title2.bold()).foregroundStyle(Theme.accent)
                    .accessibilityLabel("Plus \(s.xp) XP. Total \(state.totalXP).")
            }
            Text(savedLine(s)).font(.headline).multilineTextAlignment(.center)
            if let path = s.path {
                Text(path).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            Button("Another one") {
                text = ""; draft = nil; saved = nil; focused = true
            }
            .buttonStyle(PixelButtonStyle(fill: Theme.butter, foreground: Theme.black))
            Button("Done") { dismiss() }.frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private func savedLine(_ s: CaptureService.Saved) -> String {
        var line = "Got it — filed as \(s.kind.label.lowercased())."
        if s.remindersScheduled > 0 { line += " I'll nudge you \(s.remindersScheduled == 1 ? "once" : "\(s.remindersScheduled) times")." }
        if s.sentToInbox { line += " Wasn't 100% sure, so it's in your Inbox too." }
        return line
    }

    private func save() async {
        guard let draft else { return }
        saving = true
        defer { saving = false }
        if let s = await container.capture.save(draft) { saved = s }
    }
}

/// "Got it: DSA assignment, due Fri 5pm, remind Thu night?" — editable before saving.
struct ConfirmCard: View {
    @Binding var draft: CaptureDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: draft.kind.symbol)
                Text("Got it: \(draft.kind.label)").font(.headline)
                Spacer()
                Menu {
                    ForEach(CaptureKind.allCases) { kind in
                        Button { draft.kind = kind } label: { Label(kind.label, systemImage: kind.symbol) }
                    }
                } label: {
                    Text("Change").font(.subheadline.weight(.semibold))
                }
            }
            TextField("Title", text: $draft.title, axis: .vertical)
                .font(.title3.weight(.semibold))
            if draft.kind.usesDue {
                Toggle("Has a date", isOn: Binding(
                    get: { draft.due != nil },
                    set: { draft.due = $0 ? (draft.due ?? Date().addingTimeInterval(86_400)) : nil }
                ))
                if draft.due != nil {
                    DatePicker("When", selection: Binding(get: { draft.due ?? Date() }, set: { draft.due = $0 }),
                               displayedComponents: draft.dueHasTime ? [.date, .hourAndMinute] : [.date])
                    Toggle("Specific time", isOn: $draft.dueHasTime)
                    if let due = draft.due {
                        let n = ReminderPlanner.plan(kind: draft.kind, title: draft.title, due: due, hasTime: draft.dueHasTime).count
                        Text(n == 0 ? "No reminders (it's too soon or already passed)." : "I'll remind you \(n == 1 ? "once" : "\(n) times") before it.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if let subject = draft.subject, draft.kind == .deadline || draft.kind == .task {
                Label("Subject: \(subject)", systemImage: "graduationcap").font(.subheadline)
            }
            if let amount = draft.amount, draft.kind == .expense {
                Label("RM\(NSDecimalNumber(decimal: amount).stringValue)", systemImage: "creditcard").font(.subheadline)
            }
            if !draft.people.isEmpty {
                Label(draft.people.joined(separator: ", "), systemImage: "person.2").font(.subheadline)
            }
            Text("Goes to: \(NoteWriter.folder(for: draft.kind))/")
                .font(.caption.monospaced()).foregroundStyle(.secondary)
        }
        .card(tint: Theme.color(for: draft.kind))
    }
}
