import SwiftUI

struct SettingsView: View {
    @Environment(AppContainer.self) private var container
    @AppStorage("debug.unlocked") private var debugUnlocked = false
    @State private var versionTaps = 0

    var body: some View {
        List {
            Section("Ninth") {
                NavigationLink { VaultSettingsView() } label: {
                    LabeledContent("Vault", value: container.vault.displayName)
                }
                NavigationLink { CalendarSettingsView() } label: {
                    LabeledContent("Calendar", value: container.calendar.statusText)
                }
                Toggle("Morning briefing at 8:00", isOn: Binding(
                    get: { container.flags.isOn(.morningBriefing) },
                    set: { on in
                        container.flags.set(.morningBriefing, on)
                        Task {
                            if on { _ = await ReminderScheduler.ensurePermission(); await container.scheduleBriefing() }
                        }
                    }
                ))
            }

            Section("Privacy") {
                ForEach([FeatureFlags.Flag.appLock, .faceIDPrivate, .weather]) { flag in
                    Toggle(flag.title, isOn: Binding(get: { container.flags.isOn(flag) }, set: { container.flags.set(flag, $0) }))
                }
                Text("Everything stays on your phone and in your own iCloud vault. The only network calls: the AI model download and (if on) the weather.")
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
}
