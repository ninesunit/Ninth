import SwiftUI

struct SettingsView: View {
    @AppStorage("debug.unlocked") private var debugUnlocked = false
    @State private var versionTaps = 0

    var body: some View {
        List {
            Section("Ninth") {
                NavigationLink("Capability check") { ProbeView(isFirstRunOfBuild: false) }
                NavigationLink("AI Lab") { ModelLabView() }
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
