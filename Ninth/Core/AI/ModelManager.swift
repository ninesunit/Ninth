import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif

/// UI-facing owner of the local model: download, import, load/unload, benchmark.
@MainActor
@Observable
final class ModelManager {
    enum State: Equatable {
        case idle
        case downloading(Double, String)
        case verifying(Double)
        case loading
        case loaded
        case generating
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var loadedInfo: LoadedModelInfo?
    private(set) var lastStats: GenerationStats?
    private(set) var lastOutput: String = ""
    private(set) var memoryBeforeLoad: MemorySnapshot?
    private(set) var memoryAfterLoad: MemorySnapshot?
    private(set) var installedFiles: [URL] = []

    /// Model chosen in the AI lab; persisted.
    var selectedModelID: String {
        didSet { UserDefaults.standard.set(selectedModelID, forKey: "ai.selectedModel") }
    }

    let engine = LlamaEngine()
    private let flags: FeatureFlags
    private var downloader: ModelDownloader?
    private var activeTask: Task<Void, Never>?

    init(flags: FeatureFlags) {
        self.flags = flags
        self.selectedModelID = UserDefaults.standard.string(forKey: "ai.selectedModel") ?? ModelCatalog.defaultModel.id
        refreshInstalled()
        observeMemoryWarnings()
    }

    var selectedSpec: ModelSpec { ModelCatalog.spec(id: selectedModelID) ?? ModelCatalog.defaultModel }

    var isBusy: Bool {
        switch state {
        case .downloading, .verifying, .loading, .generating: true
        default: false
        }
    }

    // MARK: - Files

    /// GGUFs in Application Support/Models plus any dropped into Documents via the Files app.
    /// The vault's Ninth/System/Models folder when a vault is linked (set by AppContainer).
    /// Models there survive reinstalls, so they're never downloaded twice.
    var vaultModelsDir: URL? {
        didSet { refreshInstalled() }
    }

    func refreshInstalled() {
        let fm = FileManager.default
        var urls: [URL] = []
        for dir in [vaultModelsDir, Paths.models, Paths.documents].compactMap({ $0 }) {
            let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            urls += items.filter { $0.pathExtension.lowercased() == "gguf" && !urls.map(\.lastPathComponent).contains($0.lastPathComponent) }
        }
        installedFiles = urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func installedURL(_ spec: ModelSpec) -> URL? {
        installedFiles.first { $0.lastPathComponent == spec.fileName }
    }

    func isInstalled(_ spec: ModelSpec) -> Bool { installedURL(spec) != nil }

    /// Moves app-local models into the vault (once), so a reinstall doesn't need a re-download.
    func moveModelsToVault() async {
        guard let dir = vaultModelsDir, !isBusy else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        for url in (try? fm.contentsOfDirectory(at: Paths.models, includingPropertiesForKeys: nil)) ?? [] where url.pathExtension.lowercased() == "gguf" {
            let dest = dir.appendingPathComponent(url.lastPathComponent)
            if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: url); continue }
            let moved: Bool = await Task.detached(priority: .utility) {
                do {
                    try FileManager.default.copyItem(at: url, to: dest)
                    try FileManager.default.removeItem(at: url)
                    return true
                } catch { return false }
            }.value
            Log.notice(moved ? "Moved \(url.lastPathComponent) into the vault" : "Couldn't move \(url.lastPathComponent) to the vault", category: "model")
        }
        refreshInstalled()
    }

    func delete(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
            Log.notice("Deleted model \(url.lastPathComponent)", category: "model")
        } catch {
            Log.error("Couldn't delete \(url.lastPathComponent): \(error.localizedDescription)", category: "model")
        }
        refreshInstalled()
    }

    /// Copy a .gguf picked in the Files app into Application Support/Models.
    func importModel(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dest = Paths.models.appendingPathComponent(url.lastPathComponent)
        do {
            if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
            try FileManager.default.copyItem(at: url, to: dest)
            Log.notice("Imported model \(url.lastPathComponent)", category: "model")
        } catch {
            state = .failed("Import failed: \(error.localizedDescription)")
            Log.error("Import failed: \(error.localizedDescription)", category: "model")
        }
        refreshInstalled()
    }

    // MARK: - Download

    func download(_ spec: ModelSpec) {
        guard !isBusy else { return }
        let downloader = ModelDownloader()
        self.downloader = downloader
        state = .downloading(0, "Starting…")
        Log.info("Downloading \(spec.displayName) from \(spec.downloadURL.host() ?? "?")", category: "model")
        setIdleTimerDisabled(true)

        // Progress callbacks arrive on URLSession's queue; hop to the main actor.
        let onProgress: @Sendable (ModelDownloader.Progress) -> Void = { [weak self] p in
            guard let self else { return }
            Task { @MainActor in
                let detail = "\(DeviceStats.format(UInt64(max(0, p.receivedBytes)))) of \(DeviceStats.format(UInt64(max(0, p.expectedBytes))))"
                self.state = .downloading(p.fraction, detail)
            }
        }
        let onHashing: @Sendable (Double) -> Void = { [weak self] fraction in
            guard let self else { return }
            Task { @MainActor in self.state = .verifying(fraction) }
        }

        activeTask = Task { [weak self] in
            do {
                _ = try await downloader.download(spec, progress: onProgress, hashing: onHashing)
                self?.finishBusy(.idle)
            } catch is CancellationError {
                self?.finishBusy(.idle)
            } catch {
                Log.error("Download failed: \(error.localizedDescription)", category: "model")
                self?.finishBusy(.failed(error.localizedDescription))
            }
        }
    }

    func cancel() {
        downloader?.cancel()
        activeTask?.cancel()
        Log.notice("Cancelled current model task", category: "model")
    }

    // MARK: - Load / unload

    func load(url: URL) {
        guard !isBusy else { return }
        guard flags.isOn(.localLLM) else {
            state = .failed("Local AI is turned off in Debug › Feature flags.")
            return
        }
        state = .loading
        memoryBeforeLoad = MemorySnapshot.current()
        CrashBreadcrumbs.shared.note(activity: "loading model \(url.lastPathComponent)")
        Log.info("Loading \(url.lastPathComponent). Memory before: \(memoryBeforeLoad?.summary ?? "?")", category: "ai")

        var options = LlamaEngine.LoadOptions()
        options.gpuLayers = flags.isOn(.metalOffload) ? -1 : 0
        let name = url.deletingPathExtension().lastPathComponent

        activeTask = Task { [weak self, engine] in
            do {
                let info = try await engine.load(path: url.path, name: name, options: options)
                guard let self else { return }
                self.loadedInfo = info
                self.memoryAfterLoad = MemorySnapshot.current()
                CrashBreadcrumbs.shared.note(activity: "model loaded \(name)")
                Log.notice(String(format: "Loaded %@ in %.1fs (%@). Memory after: %@", info.description, info.loadSeconds, info.gpuLayers != 0 ? "Metal" : "CPU", self.memoryAfterLoad?.summary ?? "?"), category: "ai")
                self.finishBusy(.loaded)
            } catch {
                Log.error("Model load failed: \(error.localizedDescription)", category: "ai")
                CrashBreadcrumbs.shared.note(activity: "model load failed")
                self?.finishBusy(.failed(error.localizedDescription))
            }
        }
    }

    func unload(reason: String = "manual") {
        activeTask?.cancel()
        Task { [engine] in await engine.unload() }
        loadedInfo = nil
        state = .idle
        CrashBreadcrumbs.shared.note(activity: "model unloaded (\(reason))")
        Log.notice("Model unloaded (\(reason))", category: "ai")
    }

    // MARK: - Generate

    static let benchmarkMessages: [ChatMessage] = [
        ChatMessage(role: .system, content: "You are Nyx, the playful, warm on-device AI assistant of Nines, a uni student in Malaysia. Friendly, never flirty, never corporate. Keep answers short."),
        ChatMessage(role: .user, content: "Introduce yourself in two sentences, then give me one tiny thing to do today."),
    ]

    func run(prompt: String? = nil, maxTokens: Int = 128) {
        guard loadedInfo != nil, !isBusy else { return }
        var messages = ModelManager.benchmarkMessages
        if let prompt, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages[1] = ChatMessage(role: .user, content: prompt)
        }
        var options = GenerationOptions()
        options.maxTokens = maxTokens
        lastOutput = ""
        state = .generating
        CrashBreadcrumbs.shared.note(activity: "generating")

        activeTask = Task { [weak self, engine] in
            do {
                for try await event in engine.generate(messages: messages, options: options) {
                    guard let self else { return }
                    switch event {
                    case .token(let text):
                        self.lastOutput += text
                    case .finished(let stats):
                        self.lastStats = stats
                        Log.notice("Generation: \(stats.summary)", category: "ai")
                    }
                }
                self?.finishBusy(.loaded)
            } catch is CancellationError {
                self?.finishBusy(.loaded)
            } catch {
                Log.error("Generation failed: \(error.localizedDescription)", category: "ai")
                self?.finishBusy(.failed(error.localizedDescription))
            }
        }
    }

    // MARK: - Using the model from features

    /// The model file to use: the selected catalog model if downloaded, else any installed GGUF.
    var preferredModelURL: URL? {
        installedURL(selectedSpec) ?? installedFiles.first
    }

    var hasModel: Bool { preferredModelURL != nil }

    /// Loads the model if it's downloaded but not loaded. Returns whether it's ready.
    func ensureLoaded() async -> Bool {
        if loadedInfo != nil { return true }
        guard flags.isOn(.localLLM), let url = preferredModelURL else { return false }
        if case .loading = state {
            while case .loading = state { try? await Task.sleep(for: .milliseconds(200)) }
            return loadedInfo != nil
        }
        load(url: url)
        while case .loading = state { try? await Task.sleep(for: .milliseconds(200)) }
        return loadedInfo != nil
    }

    /// One-shot completion (no UI state), e.g. routing, briefings, flashcards.
    func complete(_ messages: [ChatMessage], maxTokens: Int = 200, temperature: Float = 0.4, grammar: String? = nil) async -> String? {
        guard await ensureLoaded() else { return nil }
        var options = GenerationOptions()
        options.maxTokens = maxTokens
        options.temperature = temperature
        options.grammar = grammar
        var out = ""
        do {
            for try await event in engine.generate(messages: messages, options: options) {
                if case .token(let t) = event { out += t }
            }
            return out
        } catch {
            Log.error("Completion failed: \(error.localizedDescription)", category: "ai")
            return nil
        }
    }

    // MARK: - Status text (debug screen + bug reports)

    var statusSummary: String {
        var lines: [String] = []
        lines.append("- Selected: \(selectedSpec.displayName)")
        lines.append("- Installed files: \(installedFiles.map(\.lastPathComponent).joined(separator: ", ").ifEmpty("none"))")
        lines.append("- State: \(String(describing: state))")
        if let info = loadedInfo {
            lines.append("- Loaded: \(info.description), \(DeviceStats.format(info.fileBytes)), ctx \(info.contextLength), \(info.gpuLayers != 0 ? "Metal" : "CPU"), load \(String(format: "%.1f", info.loadSeconds))s")
        } else {
            lines.append("- Loaded: no")
        }
        if let before = memoryBeforeLoad { lines.append("- Memory before load: \(before.summary)") }
        if let after = memoryAfterLoad { lines.append("- Memory after load: \(after.summary)") }
        if let stats = lastStats { lines.append("- Last run: \(stats.summary)") }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private

    private func finishBusy(_ newState: State) {
        state = newState
        downloader = nil
        setIdleTimerDisabled(false)
        refreshInstalled()
        if newState == .idle, vaultModelsDir != nil, loadedInfo == nil {
            Task { await moveModelsToVault() }
        }
    }

    private func setIdleTimerDisabled(_ disabled: Bool) {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }

    private func observeMemoryWarnings() {
        #if canImport(UIKit)
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Log.warning("Memory warning. \(MemorySnapshot.current().summary)", category: "ai")
                if self.loadedInfo != nil, self.flags.isOn(.unloadModelOnMemoryWarning), self.state != .generating {
                    self.unload(reason: "memory warning")
                }
            }
        }
        #endif
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
