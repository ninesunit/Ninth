import SwiftUI

/// Hidden debug screen (Settings › tap Version 7×): flags, status, logs.
struct DebugView: View {
    @Environment(AppContainer.self) private var container
    @AppStorage("debug.unlocked") private var debugUnlocked = false
    @State private var memory = MemorySnapshot.current()

    var body: some View {
        List {
            Section("Build") {
                LabeledContent("Version", value: BuildInfo.current.display)
                LabeledContent("Device", value: "\(BuildInfo.current.deviceName) (\(BuildInfo.current.deviceModel))")
                LabeledContent("iOS", value: BuildInfo.current.systemVersion)
            }

            Section("Memory & power") {
                LabeledContent("Footprint", value: DeviceStats.format(memory.footprintBytes))
                LabeledContent("Available", value: DeviceStats.format(memory.availableBytes))
                LabeledContent("Limit ≈", value: DeviceStats.format(memory.estimatedLimitBytes))
                LabeledContent("Thermal", value: DeviceStats.thermalStateDescription)
                LabeledContent("Low Power Mode", value: DeviceStats.isLowPowerMode ? "on" : "off")
                Button("Refresh") { memory = MemorySnapshot.current() }
            }

            Section("Feature flags") {
                ForEach(FeatureFlags.Flag.allCases) { flag in
                    Toggle(flag.title, isOn: Binding(
                        get: { container.flags.isOn(flag) },
                        set: { container.flags.set(flag, $0) }
                    ))
                }
                Button("Reset flags") { container.flags.resetAll() }
            }

            Section("AI model") {
                Text(container.models.statusSummary)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }

            Section("Storage") {
                LabeledContent("App Group", value: SharedStore.isAvailable ? "available" : "missing")
                LabeledContent("Logs folder", value: "Files › On My iPhone › Ninth › Logs")
                LabeledContent("Vault", value: container.vault.statusSummary)
                LabeledContent("Indexed items", value: "\(container.index.items.count) (\(container.index.openItems.count) open)")
                LabeledContent("Inbox", value: "\(container.index.inbox.count)")
            }

            if let state = container.creature.state {
                Section("Creature") {
                    LabeledContent("Line / stage", value: "\(state.lineID) / \(state.stage)")
                    LabeledContent("Total XP", value: "\(state.totalXP)")
                    Button("+100 Mind XP (test evolution)") { container.creature.award([.mind: 100], reason: "debug") }
                }
            }

            if let note = CrashBreadcrumbs.shared.previousSessionNote {
                Section("Previous session") {
                    Text(note).font(.footnote)
                }
            }

            Section("Logs") {
                NavigationLink("All logs (\(Log.buffer.snapshot().count))") { LogsView() }
                let errors = Log.recentErrors
                if errors.isEmpty {
                    Text("No warnings or errors 🎉").foregroundStyle(.secondary)
                } else {
                    ForEach(errors.reversed()) { entry in
                        LogRow(entry: entry)
                    }
                }
            }

            Section {
                Button("Lock debug screen", role: .destructive) { debugUnlocked = false }
            }
        }
        .navigationTitle("Debug")
    }
}

struct LogsView: View {
    @State private var entries: [LogEntry] = []
    @State private var minLevel: LogEntry.Level = .debug

    private let order: [LogEntry.Level] = [.debug, .info, .notice, .warning, .error]

    var body: some View {
        List {
            Picker("Show", selection: $minLevel) {
                ForEach(order, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            ForEach(filtered.reversed()) { LogRow(entry: $0) }
        }
        .navigationTitle("Logs")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Copy") {
                    UIPasteboard.general.string = filtered.map(\.formatted).joined(separator: "\n")
                }
            }
        }
        .refreshable { entries = Log.buffer.snapshot() }
        .onAppear { entries = Log.buffer.snapshot() }
    }

    private var filtered: [LogEntry] {
        let minIndex = order.firstIndex(of: minLevel) ?? 0
        return entries.filter { (order.firstIndex(of: $0.level) ?? 0) >= minIndex }
    }
}

struct LogRow: View {
    var entry: LogEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(entry.level.symbol)
                Text(entry.category).font(.caption.weight(.semibold))
                Spacer()
                Text(entry.date, format: .dateTime.hour().minute().second())
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Text(entry.message)
                .font(.caption.monospaced())
                .foregroundStyle(entry.level == .error ? .red : (entry.level == .warning ? .orange : .primary))
                .textSelection(.enabled)
        }
    }
}
