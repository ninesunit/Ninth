import SwiftUI

/// Capability checklist. Shown automatically on the first launch of each new build.
struct ProbeView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    var isFirstRunOfBuild: Bool

    var body: some View {
        List {
            if isFirstRunOfBuild {
                Section {
                    Text("New build installed! Here's what this phone + signing lets me do. Screenshot this and send it to Claude if anything's red.")
                        .font(.subheadline)
                }
            }

            if let run = container.probe.lastRun {
                Section {
                    ForEach(run.results) { result in
                        ProbeRow(result: result)
                    }
                } header: {
                    Text(run.oneLineSummary)
                } footer: {
                    Text("Checked \(run.date.formatted(date: .abbreviated, time: .shortened)) · \(BuildInfo.current.display)")
                }
            } else {
                Section { Text("Not run yet.").foregroundStyle(.secondary) }
            }

            Section("Try it") {
                Button("Run check again") {
                    Task { await container.probe.run(modelManager: container.models) }
                }
                .disabled(container.probe.isRunning)
                Button("Allow notifications") {
                    Task {
                        await container.probe.requestNotifications()
                        await container.probe.run(modelManager: container.models)
                    }
                }
                Button("Send test notification (5 s)") {
                    Task { await container.probe.sendTestNotification() }
                }
                Button("Test Live Activity (2 min)") {
                    container.probe.startTestLiveActivity()
                }
                .disabled(!container.flags.isOn(.liveActivities))
            }
        }
        .overlay {
            if container.probe.isRunning { ProgressView("Checking…").padding().background(.regularMaterial, in: .rect(cornerRadius: 12)) }
        }
        .navigationTitle("Capability check")
        .toolbar {
            if isFirstRunOfBuild {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct ProbeRow: View {
    var result: ProbeResult

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(result.status.emoji)
                .accessibilityLabel(result.status.rawValue)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).font(.subheadline.weight(.semibold))
                Text(result.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
