import SwiftUI

struct SettingsView: View {
    @Environment(AppContainer.self) private var container
    @AppStorage("debug.unlocked") private var debugUnlocked = false
    @State private var versionTaps = 0

    var body: some View {
        List {
            Section("Nyx") {
                NavigationLink { VaultSettingsView() } label: {
                    LabeledContent("Vault", value: container.vault.displayName)
                }
                NavigationLink { CalendarSettingsView() } label: {
                    LabeledContent("Calendar", value: container.calendar.statusText)
                }
                NavigationLink { ModulesView() } label: {
                    LabeledContent("Tabs & modules", value: container.modules.tabs.map(\.title).joined(separator: ", "))
                }
                NavigationLink { EatSetupView() } label: {
                    LabeledContent("Food finder", value: container.eat.hasGoogleKey ? "Google + Maps + OSM" : "Maps + OSM")
                }
            }

            Section("Briefings") {
                Toggle("Morning briefing", isOn: flagBinding(.morningBriefing))
                if container.flags.isOn(.morningBriefing) {
                    DatePicker("Time", selection: timeBinding(get: { container.morningBriefingMinutes }, set: { container.morningBriefingMinutes = $0 }),
                               displayedComponents: .hourAndMinute)
                }
                Toggle("Night briefing (tomorrow)", isOn: flagBinding(.nightBriefing))
                if container.flags.isOn(.nightBriefing) {
                    DatePicker("Time", selection: timeBinding(get: { container.nightBriefingMinutes }, set: { container.nightBriefingMinutes = $0 }),
                               displayedComponents: .hourAndMinute)
                }
                Text("Nyx writes these itself from your calendar, deadlines and day.").font(.caption).foregroundStyle(.secondary)
            }

            Section("Voice") {
                NavigationLink { VoiceSettingsView() } label: {
                    LabeledContent("Nyx's voice", value: container.voice.engine == .nyx ? "Her own" : "iOS voice")
                }
            }

            Section("Sound") {
                Toggle("Sound effects", isOn: Binding(get: { container.flags.isOn(.sounds) }, set: { container.flags.set(.sounds, $0); if $0 { SoundFX.shared.play(.success) } }))
                if container.flags.isOn(.sounds) {
                    Slider(value: Binding(get: { Double(SoundFX.shared.volume) }, set: { SoundFX.shared.volume = Float($0) }), in: 0.1...1) { editing in
                        if !editing { SoundFX.shared.play(.coin) }
                    }
                }
                Text("Follows the silent switch.").font(.caption).foregroundStyle(.secondary)
            }

            Section("Privacy") {
                ForEach([FeatureFlags.Flag.appLock, .faceIDPrivate, .weather, .updateCheck]) { flag in
                    Toggle(flag.title, isOn: Binding(get: { container.flags.isOn(flag) }, set: { container.flags.set(flag, $0) }))
                }
                Text("Your data stays on your phone and in your own iCloud vault. Network use: AI model download, weather (if on), update check (if on), place search, and add-on updates from your GitHub repo.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Tools") {
                NavigationLink("Inbox") { InboxView() }
                NavigationLink("Coming up") { DueListView() }
                NavigationLink("AI Lab") { ModelLabView() }
                NavigationLink("Capability check") { ProbeView(isFirstRunOfBuild: false) }
                NavigationLink("Report a bug") { BugReportView() }
            }

            Section {
                if debugUnlocked {
                    NavigationLink("Debug") { DebugView() }
                }
                Button {
                    versionTaps += 1
                    if versionTaps >= 7 && !debugUnlocked {
                        debugUnlocked = true
                        Log.notice("Debug screen unlocked", category: "settings")
                    }
                } label: {
                    LabeledContent("Version", value: BuildInfo.current.display)
                }
                .foregroundStyle(.primary)
                .accessibilityHint("Tap seven times to unlock the debug screen")
            } footer: {
                Text(debugUnlocked ? "Debug unlocked." : (versionTaps > 2 && versionTaps < 7 ? "\(7 - versionTaps) more…" : ""))
            }
        }
        .navigationTitle("Settings")
    }

    private func flagBinding(_ flag: FeatureFlags.Flag) -> Binding<Bool> {
        Binding(get: { container.flags.isOn(flag) }, set: { on in
            container.flags.set(flag, on)
            Task {
                if on { _ = await ReminderScheduler.ensurePermission() }
                await container.scheduleBriefing()
            }
        })
    }

    private func timeBinding(get: @escaping () -> Int, set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding(get: {
            let m = get()
            return ReminderPlanner.calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: { d in
            let c = ReminderPlanner.calendar.dateComponents([.hour, .minute], from: d)
            set((c.hour ?? 8) * 60 + (c.minute ?? 0))
            Task { await container.scheduleBriefing() }
        })
    }
}
