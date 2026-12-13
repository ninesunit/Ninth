import SwiftUI
import UniformTypeIdentifiers

/// Phase 0 AI lab: download / import a GGUF, load it, run a prompt, see tokens/sec + RAM.
struct ModelLabView: View {
    @Environment(AppContainer.self) private var container
    @State private var confirmDownload: ModelSpec?
    @State private var showImporter = false
    @State private var prompt = ""

    private var models: ModelManager { container.models }

    var body: some View {
        List {
            stateSection
            catalogSection
            installedSection
            if models.loadedInfo != nil { runSection }
            if let info = models.loadedInfo { infoSection(info) }
        }
        .navigationTitle("AI Lab")
        .onAppear { models.refreshInstalled() }
        .confirmationDialog(
            "Download \(confirmDownload?.displayName ?? "")?",
            isPresented: Binding(get: { confirmDownload != nil }, set: { if !$0 { confirmDownload = nil } }),
            titleVisibility: .visible,
            presenting: confirmDownload
        ) { spec in
            Button("Download \(DeviceStats.format(UInt64(spec.approxBytes)))") { models.download(spec) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("One-time download from Hugging Face. Use Wi-Fi and keep Ninth open until it finishes.")
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType(filenameExtension: "gguf") ?? .data, .data]) { result in
            if case .success(let url) = result { models.importModel(from: url) }
        }
    }

    @ViewBuilder
    private var stateSection: some View {
        Section("Status") {
            switch models.state {
            case .idle:
                Text(models.loadedInfo == nil ? "No model loaded" : "Ready")
            case .downloading(let fraction, let detail):
                VStack(alignment: .leading) {
                    ProgressView(value: fraction) { Text("Downloading… \(Int(fraction * 100))%") }
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Button("Cancel download", role: .destructive) { models.cancel() }
            case .verifying(let fraction):
                ProgressView(value: fraction) { Text("Checking file integrity…") }
            case .loading:
                ProgressView("Loading model into memory…")
            case .loaded:
                Label("Loaded", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .generating:
                HStack {
                    ProgressView()
                    Text("Thinking…")
                    Spacer()
                    Button("Stop") { models.cancel() }
                }
            case .failed(let message):
                Label(message, systemImage: "xmark.octagon").foregroundStyle(.red)
            }
            let mem = MemorySnapshot.current()
            Text(mem.summary).font(.caption.monospaced()).foregroundStyle(.secondary)
        }
    }

    private var catalogSection: some View {
        Section {
            ForEach(ModelCatalog.all) { spec in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spec.displayName).font(.subheadline.weight(.semibold))
                        Text("\(DeviceStats.format(UInt64(spec.approxBytes))) · \(spec.note)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if models.isInstalled(spec) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            .accessibilityLabel("Downloaded")
                    } else {
                        Button("Get") { confirmDownload = spec }
                            .buttonStyle(.bordered)
                            .disabled(models.isBusy)
                    }
                }
            }
            Button("Import .gguf from Files…") { showImporter = true }
                .disabled(models.isBusy)
        } header: {
            Text("Models")
        } footer: {
            Text("You can also drop a .gguf into Files › On My iPhone › Ninth.")
        }
    }

    private var installedSection: some View {
        Section("On this phone") {
            if models.installedFiles.isEmpty {
                Text("Nothing yet").foregroundStyle(.secondary)
            }
            ForEach(models.installedFiles, id: \.self) { url in
                HStack {
                    VStack(alignment: .leading) {
                        Text(url.lastPathComponent).font(.footnote.monospaced())
                        Text(fileSize(url)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Load") { models.load(url: url) }
                        .buttonStyle(.borderedProminent)
                        .disabled(models.isBusy)
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { models.delete(url) }
                }
            }
            if models.loadedInfo != nil {
                Button("Unload model", role: .destructive) { models.unload() }
                    .disabled(models.isBusy)
            }
        }
    }

    private var runSection: some View {
        Section("Talk to it") {
            TextField("Ask something (or leave empty for the benchmark prompt)", text: $prompt, axis: .vertical)
                .lineLimit(1...4)
            Button("Run") { models.run(prompt: prompt) }
                .disabled(models.isBusy)
            if !models.lastOutput.isEmpty {
                Text(models.lastOutput)
                    .font(.body)
                    .textSelection(.enabled)
            }
            if let stats = models.lastStats {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(format: "%.1f tokens/sec", stats.generationTokensPerSecond))
                        .font(.title2.bold())
                    Text(stats.summary).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func infoSection(_ info: LoadedModelInfo) -> some View {
        Section("Model details") {
            LabeledContent("Model", value: info.description)
            LabeledContent("Parameters", value: String(format: "%.2f B", Double(info.parameterCount) / 1e9))
            LabeledContent("File", value: DeviceStats.format(info.fileBytes))
            LabeledContent("Context", value: "\(info.contextLength) tokens")
            LabeledContent("Runs on", value: info.gpuLayers != 0 ? "GPU (Metal)" : "CPU")
            LabeledContent("Load time", value: String(format: "%.1f s", info.loadSeconds))
            if let before = models.memoryBeforeLoad, let after = models.memoryAfterLoad {
                LabeledContent("RAM used by model", value: DeviceStats.format(after.footprintBytes > before.footprintBytes ? after.footprintBytes - before.footprintBytes : 0))
            }
            Text(info.systemInfo).font(.caption2.monospaced()).foregroundStyle(.secondary)
        }
    }

    private func fileSize(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return DeviceStats.format(UInt64(size))
    }
}
