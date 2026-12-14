import AVFoundation
import Observation
import Speech

/// Hold-to-talk transcription, on-device when the phone supports it (iPhone 15 does for English).
@MainActor
@Observable
final class VoiceCapture {
    private(set) var transcript = ""
    private(set) var isRecording = false
    private(set) var errorMessage: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))

    func start() async {
        guard !isRecording else { return }
        errorMessage = nil
        transcript = ""
        guard await Self.requestPermissions() else {
            errorMessage = "Ninth needs Microphone + Speech Recognition access (Settings › Ninth)."
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Speech recognition isn't available right now."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            self.request = request

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTapBlock(request))
            engine.prepare()
            try engine.start()
            isRecording = true

            task = recognizer.recognitionTask(with: request, resultHandler: Self.makeResultHandler { [weak self] text, isFinal, error in
                guard let self else { return }
                if let text { self.transcript = text }
                if error != nil || isFinal { self.stopEngine() }
            })
            Log.info("Voice capture started (on-device: \(request.requiresOnDeviceRecognition))", category: "capture")
        } catch {
            errorMessage = "Couldn't start the mic: \(error.localizedDescription)"
            Log.error("Voice start failed: \(error.localizedDescription)", category: "capture")
            stopEngine()
        }
    }

    /// Stops listening; the final transcript arrives shortly after.
    func stop() {
        request?.endAudio()
        stopEngine()
    }

    private func stopEngine() {
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // Built outside the main actor: these run on audio / speech threads.
    nonisolated private static func makeTapBlock(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        nonisolated(unsafe) let request = request
        return { buffer, _ in request.append(buffer) }
    }

    nonisolated private static func makeResultHandler(
        _ onMain: @escaping @MainActor (String?, Bool, Error?) -> Void
    ) -> (SFSpeechRecognitionResult?, Error?) -> Void {
        return { result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let message = error.map { $0.localizedDescription }
            Task { @MainActor in onMain(text, isFinal, message.map { NSError(domain: "speech", code: 0, userInfo: [NSLocalizedDescriptionKey: $0]) }) }
        }
    }

    nonisolated private static func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}
