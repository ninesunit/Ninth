import SwiftUI
import UniformTypeIdentifiers

struct VoiceSettingsView: View {
    @Environment(AppContainer.self) private var container
    @State private var importing = false
    @State private var message: String?

    static let colabURL = URL(string: "https://colab.research.google.com/github/ninesunit/Ninth/blob/HEAD/voice/Nyx_voice_training.ipynb")!

    var body: some View {
        let v = container.voice
        Form {
            Section {
                HStack {
                    Image(systemName: v.engine == .nyx ? "waveform.circle.fill" : "waveform.circle").font(.title).foregroundStyle(Theme.purple)
                    VStack(alignment: .leading) {
                        Text(v.engine == .nyx ? "Nyx's own voice" : "Built-in iOS voice").font(.headline)
                        Text(v.status).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button("Say hi") { v.speak("Hi! I'm Nyx. Want it quick, clear, and without the fluff? Let's go.", force: true) }
            }
            Section("When Nyx talks") {
                Toggle("Nyx speaks", isOn: Binding(get: { v.enabled }, set: { v.enabled = $0 }))
                Toggle("Read Ask answers aloud", isOn: Binding(get: { v.speakAnswers }, set: { v.speakAnswers = $0 }))
                Toggle("Say her pokes on Home out loud", isOn: Binding(get: { v.speakQuips }, set: { v.speakQuips = $0 }))
                VStack(alignment: .leading) {
                    Text("Speed \(String(format: "%.1f", v.speed))×").font(.subheadline)
                    Slider(value: Binding(get: { v.speed }, set: { v.speed = $0 }), in: 0.7...1.4, step: 0.05)
                }
                Text("Talk mode (the mic on Home) always answers out loud.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Link(destination: Self.colabURL) { Label("Train her voice in Colab (free)", systemImage: "graduationcap") }
                Button { importing = true } label: { Label("Import nyx-voice.zip", systemImage: "square.and.arrow.down") }
                if v.hasNyxVoice { Button("Remove her voice", role: .destructive) { v.removeNyxVoice() } }
                if let message { Text(message).font(.caption) }
            } header: {
                Text("Her trained voice")
            } footer: {
                Text("Open the notebook, tap Runtime › Run all, upload her clips, wait ~2–3 h. Save the nyx-voice.zip it gives you into your vault's Nyx/System/Voices/ folder and Nyx installs it by herself — or import it here. It runs fully offline.")
            }
        }
        .navigationTitle("Voice")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.zip]) { result in
            guard case .success(let url) = result else { return }
            Task {
                let ok = await v.install(zip: url)
                message = ok ? "Installed — tap Say hi." : v.status
                if ok {
                    // Keep a copy in the vault so reinstalls restore it automatically.
                    let scoped = url.startAccessingSecurityScopedResource()
                    if let d = try? Data(contentsOf: url) { try? await container.vault.io.writeData(d, to: "Nyx/System/Voices/nyx-voice.zip") }
                    if scoped { url.stopAccessingSecurityScopedResource() }
                }
            }
        }
    }
}
