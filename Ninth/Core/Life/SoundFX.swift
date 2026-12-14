import AVFoundation
import Foundation

/// Tiny chiptune synth: every sound is generated in code (square/triangle/noise with
/// envelopes), matching the pixel style. Uses the `.ambient` session so it mixes with music
/// and respects the silent switch. Toggle: Settings › Sound effects.
final class SoundFX: @unchecked Sendable {
    static let shared = SoundFX()

    enum Effect: CaseIterable, Sendable {
        case tap, select, success, coin, levelUp, error, whoosh, questDone, hit, open, pop, tick
    }

    private let engine = AVAudioEngine()
    private let players: [AVAudioPlayerNode]
    private var buffers: [Effect: AVAudioPCMBuffer] = [:]
    private let format: AVAudioFormat
    private let queue = DispatchQueue(label: "com.ninesunit.ninth.sfx")
    private var next = 0
    private var started = false

    var enabled: Bool {
        UserDefaults.standard.object(forKey: "flag.sounds") as? Bool ?? true
    }
    var volume: Float {
        get { UserDefaults.standard.object(forKey: "sound.volume") as? Float ?? 0.6 }
        set { UserDefaults.standard.set(newValue, forKey: "sound.volume") }
    }

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        players = (0..<4).map { _ in AVAudioPlayerNode() }
        for p in players {
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
        }
        for e in Effect.allCases { buffers[e] = Self.render(e, format: format) }
    }

    func play(_ effect: Effect) {
        guard enabled else { return }
        queue.async { [self] in
            if !started {
                do {
                    try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
                    try AVAudioSession.sharedInstance().setActive(true)
                    try engine.start()
                    started = true
                } catch {
                    return
                }
            }
            if !engine.isRunning { try? engine.start() }
            guard let buffer = buffers[effect] else { return }
            let player = players[next % players.count]
            next += 1
            player.volume = volume
            player.stop()
            player.scheduleBuffer(buffer, at: nil, options: [])
            player.play()
        }
    }

    // MARK: Synthesis

    private struct Note { var freq: Double; var dur: Double; var wave: Wave = .square; var vol: Double = 0.35; var slideTo: Double? = nil }
    private enum Wave { case square, triangle, noise, pulse25 }

    private static func notes(for e: Effect) -> [Note] {
        switch e {
        case .tap: [Note(freq: 880, dur: 0.035, wave: .pulse25, vol: 0.18)]
        case .tick: [Note(freq: 1320, dur: 0.02, wave: .pulse25, vol: 0.12)]
        case .select: [Note(freq: 660, dur: 0.04, wave: .square, vol: 0.2), Note(freq: 990, dur: 0.05, wave: .square, vol: 0.2)]
        case .pop: [Note(freq: 400, dur: 0.06, wave: .triangle, vol: 0.4, slideTo: 900)]
        case .open: [Note(freq: 300, dur: 0.12, wave: .triangle, vol: 0.3, slideTo: 700)]
        case .whoosh: [Note(freq: 0, dur: 0.18, wave: .noise, vol: 0.15)]
        case .success: [Note(freq: 784, dur: 0.07), Note(freq: 1046, dur: 0.12)]
        case .coin: [Note(freq: 988, dur: 0.06, wave: .square, vol: 0.25), Note(freq: 1319, dur: 0.2, wave: .square, vol: 0.25)]
        case .questDone: [Note(freq: 523, dur: 0.08), Note(freq: 659, dur: 0.08), Note(freq: 784, dur: 0.08), Note(freq: 1046, dur: 0.22, wave: .triangle, vol: 0.45)]
        case .levelUp: [Note(freq: 523, dur: 0.09), Note(freq: 659, dur: 0.09), Note(freq: 784, dur: 0.09), Note(freq: 1046, dur: 0.09),
                        Note(freq: 784, dur: 0.09), Note(freq: 1046, dur: 0.09), Note(freq: 1319, dur: 0.35, wave: .triangle, vol: 0.5)]
        case .error: [Note(freq: 196, dur: 0.12, wave: .square, vol: 0.3), Note(freq: 147, dur: 0.2, wave: .square, vol: 0.3)]
        case .hit: [Note(freq: 0, dur: 0.08, wave: .noise, vol: 0.35), Note(freq: 220, dur: 0.1, wave: .square, vol: 0.25, slideTo: 80)]
        }
    }

    private static func render(_ e: Effect, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sr = format.sampleRate
        let ns = notes(for: e)
        let total = Int(ns.reduce(0) { $0 + $1.dur } * sr) + 1
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total)),
              let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(total)
        var i = 0
        var phase = 0.0
        var noise: UInt32 = 0x1234_5678
        for n in ns {
            let count = Int(n.dur * sr)
            for k in 0..<count {
                let t = Double(k) / Double(count)
                let f = n.slideTo.map { n.freq + ($0 - n.freq) * t } ?? n.freq
                phase += f / sr
                let p = phase - floor(phase)
                var v: Double
                switch n.wave {
                case .square: v = p < 0.5 ? 1 : -1
                case .pulse25: v = p < 0.25 ? 1 : -1
                case .triangle: v = 4 * abs(p - 0.5) - 1
                case .noise:
                    noise ^= noise << 13; noise ^= noise >> 17; noise ^= noise << 5
                    v = Double(noise % 2000) / 1000 - 1
                }
                // short attack, exponential-ish decay: punchy, never clicky
                let env = min(1, Double(k) / 60) * pow(1 - t, 1.6)
                if i < total { out[i] = Float(v * n.vol * env) }
                i += 1
            }
        }
        return buffer
    }
}
