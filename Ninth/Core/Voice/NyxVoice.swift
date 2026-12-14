import AVFoundation
import Foundation
import Observation
import SherpaOnnxSwift

/// Nyx's voice. Uses her own trained neural voice (Piper/VITS via sherpa-onnx, fully on-device) once
/// `nyx-voice.zip` is installed; until then the nicest built-in female iOS voice.
@MainActor
@Observable
final class NyxVoice {
    enum Engine: Equatable { case nyx, system }

    private(set) var engine: Engine = .system
    private(set) var speaking = false
    private(set) var status: String = "Built-in iOS voice (train hers in Colab)"
    var enabled: Bool = UserDefaults.standard.object(forKey: "voice.enabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(enabled, forKey: "voice.enabled") }
    }
    /// Read Ask answers aloud automatically.
    var speakAnswers: Bool = UserDefaults.standard.object(forKey: "voice.answers") as? Bool ?? true {
        didSet { UserDefaults.standard.set(speakAnswers, forKey: "voice.answers") }
    }
    /// Say her pokes/quips out loud when you tap her on Home.
    var speakQuips: Bool = UserDefaults.standard.object(forKey: "voice.quips") as? Bool ?? false {
        didSet { UserDefaults.standard.set(speakQuips, forKey: "voice.quips") }
    }
    var speed: Double = UserDefaults.standard.object(forKey: "voice.speed") as? Double ?? 1.0 {
        didSet { UserDefaults.standard.set(speed, forKey: "voice.speed") }
    }

    @ObservationIgnored private let tts = NeuralTTS()
    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private let audio = AVAudioEngine()
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private var playToken = 0

    nonisolated static var voiceDir: URL { Paths.applicationSupport.appendingPathComponent("Voices/nyx", isDirectory: true) }

    init() {
        audio.attach(player)
        Task { await loadIfInstalled() }
    }

    var hasNyxVoice: Bool { FileManager.default.fileExists(atPath: Self.voiceDir.appendingPathComponent("tokens.txt").path) }

    // MARK: Install

    /// Looks in the vault (`Nyx/System/Voices/`) for a new nyx-voice.zip and installs it — no taps needed.
    func installFromVault(_ vault: VaultStore) async {
        let dir = await vault.io.url("Nyx/System/Voices")
        let zips = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension.lowercased() == "zip" }
        guard let newest = zips.max(by: { modDate($0) < modDate($1) }) else { return }
        let stamp = "\(newest.lastPathComponent)@\(modDate(newest).timeIntervalSince1970)"
        guard UserDefaults.standard.string(forKey: "voice.installed") != stamp || !hasNyxVoice else { return }
        if await install(zip: newest) { UserDefaults.standard.set(stamp, forKey: "voice.installed") }
    }

    private func modDate(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }

    /// Unpacks a voice zip (nyx.onnx + tokens.txt + espeak-ng-data/) into Application Support.
    @discardableResult
    func install(zip url: URL) async -> Bool {
        status = "Installing Nyx's voice…"
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordError: NSError?
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { u in data = try? Data(contentsOf: u) }
        guard let data else { status = "Couldn't read that zip."; return false }
        let ok = await Task.detached(priority: .userInitiated) { () -> Bool in
            NyxVoice.unpack(data, to: NyxVoice.voiceDir)
        }.value
        guard ok else { status = "That zip isn't a Nyx voice (needs tokens.txt + an .onnx model)."; return false }
        await loadIfInstalled()
        Log.notice("Nyx voice installed from \(url.lastPathComponent)", category: "voice")
        return engine == .nyx
    }

    nonisolated static func unpack(_ data: Data, to dir: URL) -> Bool {
        let zip = ZipReader(data: data)
        let entries = zip.entries()
        // Files may sit at the zip root or inside one folder: strip a shared first folder.
        let names = entries.map(\.name).filter { !$0.hasSuffix("/") }
        guard let tokens = names.first(where: { $0.hasSuffix("tokens.txt") }), names.contains(where: { $0.hasSuffix(".onnx") }) else { return false }
        let prefix = tokens.hasSuffix("/tokens.txt") || tokens.contains("/") ? String(tokens.dropLast("tokens.txt".count)) : ""
        let tmp = dir.deletingLastPathComponent().appendingPathComponent("nyx-installing", isDirectory: true)
        try? FileManager.default.removeItem(at: tmp)
        for e in entries where !e.name.hasSuffix("/") && e.name.hasPrefix(prefix) {
            let rel = String(e.name.dropFirst(prefix.count))
            guard !rel.isEmpty, !rel.contains(".."), let bytes = zip.read(e) else { continue }
            let out = tmp.appendingPathComponent(rel)
            try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard (try? bytes.write(to: out)) != nil else { return false }
        }
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? FileManager.default.moveItem(at: tmp, to: dir)) != nil
    }

    func loadIfInstalled() async {
        guard hasNyxVoice else { engine = .system; status = "Built-in iOS voice (train hers in Colab)"; return }
        let dir = Self.voiceDir
        let model = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).first { $0.hasSuffix(".onnx") }
        guard let model else { engine = .system; return }
        let ok = await tts.load(model: dir.appendingPathComponent(model).path,
                                tokens: dir.appendingPathComponent("tokens.txt").path,
                                dataDir: dir.appendingPathComponent("espeak-ng-data").path)
        engine = ok ? .nyx : .system
        status = ok ? "Nyx's own voice (on-device)" : "Her voice files didn't load — using the iOS voice."
    }

    func removeNyxVoice() {
        try? FileManager.default.removeItem(at: Self.voiceDir)
        UserDefaults.standard.removeObject(forKey: "voice.installed")
        Task { await tts.unload(); await loadIfInstalled() }
    }

    // MARK: Speak

    func speak(_ raw: String, force: Bool = false) {
        guard enabled || force else { return }
        let text = Self.speakable(raw)
        guard !text.isEmpty else { return }
        stop()
        playToken += 1
        let token = playToken
        speaking = true
        if engine == .nyx {
            Task {
                let speed = Float(self.speed)
                guard let out = await tts.generate(text, speed: speed), token == playToken else {
                    if token == playToken { systemSpeak(text) }
                    return
                }
                play(out.samples, sampleRate: out.sampleRate, token: token)
            }
        } else {
            systemSpeak(text)
        }
    }

    func stop() {
        playToken += 1
        player.stop()
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        speaking = false
    }

    private func activateSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? s.setActive(true)
    }

    private func finish(_ token: Int) {
        guard token == playToken else { return }
        speaking = false
        let s = AVAudioSession.sharedInstance()
        try? s.setActive(false, options: .notifyOthersOnDeactivation)
        try? s.setCategory(.ambient, options: [.mixWithOthers])
    }

    private func play(_ samples: [Float], sampleRate: Int, token: Int) {
        guard !samples.isEmpty, let format = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { finish(token); return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            buffer.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        activateSession()
        audio.disconnectNodeOutput(player)
        audio.connect(player, to: audio.mainMixerNode, format: format)
        do { if !audio.isRunning { try audio.start() } } catch { finish(token); return }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.finish(token) }
        }
        player.play()
    }

    private func systemSpeak(_ text: String) {
        activateSession()
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.bestSystemVoice()
        u.rate = AVSpeechUtteranceDefaultSpeechRate * Float(0.95 * speed)
        u.pitchMultiplier = 1.08
        synth.speak(u)
        let token = playToken
        // AVSpeechSynthesizer delegate would need NSObject plumbing; poll lightly instead.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            while let self, self.synth.isSpeaking, token == self.playToken { try? await Task.sleep(for: .milliseconds(250)) }
            self?.finish(token)
        }
    }

    /// The best-sounding female English voice installed (premium > enhanced > default).
    nonisolated static func bestSystemVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        func rank(_ v: AVSpeechSynthesisVoice) -> Int {
            var r = 0
            if v.gender == .female { r += 100 }
            switch v.quality { case .premium: r += 30; case .enhanced: r += 20; default: break }
            if ["en-US", "en-GB", "en-AU"].contains(v.language) { r += 5 }
            if v.name.contains("Samantha") || v.name.contains("Ava") || v.name.contains("Zoe") { r += 3 }
            return r
        }
        return voices.max { rank($0) < rank($1) } ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    /// Strips markdown, citations and emoji so speech sounds natural.
    nonisolated static func speakable(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"\[(\d+)\]"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[*_`#>]"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\[\[([^\]|]+)(\|[^\]]+)?\]\]"#, with: "$1", options: .regularExpression)
        t = String(t.unicodeScalars.filter { !($0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x2000)) })
        return t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The neural engine lives off the main thread (generation takes ~0.2–1 s per sentence on A16).
actor NeuralTTS {
    private var tts: SherpaOnnxOfflineTtsWrapper?

    func load(model: String, tokens: String, dataDir: String) -> Bool {
        let vits = sherpaOnnxOfflineTtsVitsModelConfig(model: model, lexicon: "", tokens: tokens, dataDir: dataDir,
                                                       noiseScale: 0.667, noiseScaleW: 0.8, lengthScale: 1.0)
        let modelConfig = sherpaOnnxOfflineTtsModelConfig(vits: vits, numThreads: 2, debug: 0, provider: "cpu")
        var config = sherpaOnnxOfflineTtsConfig(model: modelConfig, maxNumSentences: 1)
        let w = SherpaOnnxOfflineTtsWrapper(config: &config)
        guard w.tts != nil, w.sampleRate > 0 else { return false }
        tts = w
        return true
    }

    func unload() { tts = nil }

    func generate(_ text: String, speed: Float) -> (samples: [Float], sampleRate: Int)? {
        guard let tts else { return nil }
        let a = tts.generate(text: text, sid: 0, speed: speed)
        let s = a.samples
        return s.isEmpty ? nil : (s, Int(a.sampleRate))
    }
}
