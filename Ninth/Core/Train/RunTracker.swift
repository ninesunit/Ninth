import Foundation
import Observation
import CoreLocation
import AVFoundation
import GRDB

/// Strava-style run tracking: background GPS, live pace, km splits with voice cues,
/// auto-pause, optional run-walk intervals, Live Activity, saves to Health (with route),
/// the vault and Body XP. Runs from Strava arrive separately via Health.
@MainActor
@Observable
final class RunTracker: NSObject, CLLocationManagerDelegate {
    enum State: Equatable { case idle, running, paused }

    private(set) var state: State = .idle
    private(set) var points: [TrainMath.RunPoint] = []
    private(set) var meters: Double = 0
    private(set) var startDate: Date?
    private(set) var movingSeconds: Double = 0
    private(set) var currentPace: Double = 0        // s/km, last ~30 s
    private(set) var splits: [Double] = []
    private(set) var autoPaused = false
    private(set) var runs: [RunRecord] = []
    private(set) var lastSummary: String?

    var intervals: (run: Int, walk: Int)?           // seconds, run-walk mode
    var voiceCues = UserDefaults.standard.object(forKey: "run.voice") as? Bool ?? true {
        didSet { UserDefaults.standard.set(voiceCues, forKey: "run.voice") }
    }

    private let manager = CLLocationManager()
    private let speech = AVSpeechSynthesizer()
    private var lastTick: Date?
    private var slowSince: Date?
    private var nextKm = 1000.0
    private var intervalPhaseStart: Date?
    private var inRunPhase = true

    private let db: AppDatabase
    private let vault: VaultStore
    private let creature: CreatureStore
    private let rules: RuleEngine
    private let flags: FeatureFlags

    init(db: AppDatabase, vault: VaultStore, creature: CreatureStore, rules: RuleEngine, flags: FeatureFlags) {
        self.db = db
        self.vault = vault
        self.creature = creature
        self.rules = rules
        self.flags = flags
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 3
    }

    func reload() async {
        runs = (try? await db.reader.read { db in try RunRecord.order(Column("start").desc).limit(100).fetchAll(db) }) ?? []
    }

    // MARK: Control

    func start() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        points = []; meters = 0; movingSeconds = 0; splits = []; currentPace = 0; nextKm = 1000
        startDate = Date(); lastTick = Date(); slowSince = nil; autoPaused = false
        intervalPhaseStart = intervals == nil ? nil : Date(); inRunPhase = true
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        state = .running
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .mixWithOthers])
        say("Run started. Let's go.")
        SoundFX.shared.play(.open)
        LiveActivities.start(kind: .jog, title: "0.00 km", subtitle: "Pace –:––", start: Date(), end: Date().addingTimeInterval(6 * 3600),
                             sprite: creature.currentStage?.sprite ?? "", accent: 0x74C77F, enabled: flags.isOn(.liveActivities), countsUp: true)
        Task { await tickLoop() }
    }

    func pause() { guard state == .running else { return }; state = .paused; say("Paused.") }
    func resume() { guard state == .paused else { return }; state = .running; lastTick = Date(); say("Resumed.") }

    func discard() {
        manager.stopUpdatingLocation()
        state = .idle
        LiveActivities.end(kind: .jog)
    }

    func finish() async {
        guard let start = startDate else { return }
        manager.stopUpdatingLocation()
        state = .idle
        LiveActivities.end(kind: .jog)
        guard meters >= 100 else { lastSummary = "Too short to save (under 100 m)."; return }
        let end = Date()
        let gain = TrainMath.elevationGain(points)
        let run = RunRecord(start: start, seconds: movingSeconds, meters: meters, elevationGain: gain,
                            route: try? JSONEncoder().encode(points), splits: try? JSONEncoder().encode(splits))
        let saved: Int64? = try? await db.writer.write { db in var r = run; try r.insert(db); return r.id }
        let km = meters / 1000
        let pace = TrainMath.pace(secondsPerKm: movingSeconds / max(0.01, km))
        let pbs = await newPersonalBests()
        lastSummary = String(format: "%.2f km in %@ (%@ /km)", km, TrainMath.duration(movingSeconds), pace) + (pbs.isEmpty ? "" : " — new PB: " + pbs.joined(separator: ", ") + " 🏆")
        say(String(format: "Run complete. %.2f kilometres.", km) + (pbs.isEmpty ? "" : " New personal best!"))
        creature.award([.body: min(60, 10 + Int(km * 6)), .bond: 1], reason: String(format: "run %.1f km", km))
        await rules.handle(.workout)
        var note = MarkdownNote()
        note["type"] = "workout"
        note["kind"] = "run"
        note["created"] = NoteDate.format(start, includeTime: true)
        note["distance_km"] = String(format: "%.2f", km)
        note["duration"] = TrainMath.duration(movingSeconds)
        note["pace"] = pace
        note.body = "# Run \(String(format: "%.1f", km)) km\n\n" + splits.enumerated().map { "- km \($0.offset + 1): \(TrainMath.pace(secondsPerKm: $0.element))" }.joined(separator: "\n") + "\n"
        _ = try? await vault.io.createNote(note, folder: "Body/Runs", title: "\(NoteDate.format(start, includeTime: false)) Run \(String(format: "%.1f", km)) km")
        if UserDefaults.standard.object(forKey: "gym.saveToHealth") as? Bool ?? true, let saved,
           await HealthWriter.saveRun(start: start, end: end, meters: meters, points: points) {
            _ = try? await db.writer.write { db in try db.execute(sql: "UPDATE run SET healthSaved = 1 WHERE id = ?", arguments: [saved]) }
        }
        SoundFX.shared.play(.questDone)
        await reload()
    }

    // MARK: Stats

    struct PB: Identifiable { var label: String; var seconds: Double; var id: String { label } }

    /// Fastest 1k / 5k / 10k and the longest run.
    func personalBests() -> [PB] {
        var out: [PB] = []
        for (label, m) in [("1 km", 1000.0), ("5 km", 5000.0), ("10 km", 10_000.0)] {
            if let best = runs.compactMap({ TrainMath.bestEffort($0.points, meters: m) }).min() { out.append(PB(label: label, seconds: best)) }
        }
        return out
    }

    private func newPersonalBests() async -> [String] {
        let previous = runs
        var out: [String] = []
        for (label, m) in [("1 km", 1000.0), ("5 km", 5000.0), ("10 km", 10_000.0)] {
            guard let now = TrainMath.bestEffort(points, meters: m) else { continue }
            let before = previous.compactMap { TrainMath.bestEffort($0.points, meters: m) }.min()
            if before.map({ now < $0 }) ?? !previous.isEmpty { out.append(label) }
        }
        return out
    }

    var weeklyKm: [(week: String, km: Double)] {
        var cal = Calendar(identifier: .iso8601); cal.timeZone = NoteDate.timeZone
        let grouped = Dictionary(grouping: runs) { r -> String in
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: r.start)
            return String(format: "W%02d", c.weekOfYear ?? 0)
        }
        return grouped.map { (week: $0.key, km: $0.value.reduce(0) { $0 + $1.meters } / 1000) }.sorted { $0.week < $1.week }.suffix(8).map { $0 }
    }

    // MARK: Loop + location

    private func tickLoop() async {
        while state != .idle {
            try? await Task.sleep(for: .seconds(1))
            guard state == .running else { lastTick = Date(); continue }
            let now = Date()
            if !autoPaused { movingSeconds += now.timeIntervalSince(lastTick ?? now) }
            lastTick = now
            if let iv = intervals, let phaseStart = intervalPhaseStart {
                let length = Double(inRunPhase ? iv.run : iv.walk)
                if now.timeIntervalSince(phaseStart) >= length {
                    inRunPhase.toggle()
                    intervalPhaseStart = now
                    say(inRunPhase ? "Run!" : "Walk.")
                    SoundFX.shared.play(.select)
                }
            }
            if Int(movingSeconds) % 5 == 0 {
                LiveActivities.update(kind: .jog, title: String(format: "%.2f km", meters / 1000), subtitle: "Pace \(TrainMath.pace(secondsPerKm: currentPace))")
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let fresh = locations.filter { $0.horizontalAccuracy > 0 && $0.horizontalAccuracy < 30 }
            .map { TrainMath.RunPoint(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude, alt: $0.altitude, t: $0.timestamp.timeIntervalSince1970) }
        let speeds = locations.map(\.speed)
        Task { @MainActor in self.ingest(fresh, speeds: speeds) }
    }

    private func ingest(_ fresh: [TrainMath.RunPoint], speeds: [Double]) {
        guard state == .running else { return }
        for p in fresh {
            if let last = points.last {
                let d = TrainMath.distance(last, p)
                if d > 100 { continue }   // GPS jump
                if !autoPaused { meters += d }
            }
            points.append(p)
        }
        // Auto-pause: standing still for 8 s.
        let speed = speeds.last ?? 0
        if speed >= 0 && speed < 0.6 {
            if slowSince == nil { slowSince = Date() }
            if let s = slowSince, Date().timeIntervalSince(s) > 8, !autoPaused { autoPaused = true; say("Auto paused.") }
        } else {
            slowSince = nil
            if autoPaused { autoPaused = false; say("Resumed.") }
        }
        // Pace over the last ~30 s.
        if let last = points.last, let anchor = points.last(where: { last.t - $0.t >= 30 }) {
            let i = points.firstIndex(of: anchor) ?? 0
            let d = TrainMath.cumulative(Array(points[i...])).last ?? 0
            if d > 20 { currentPace = (last.t - anchor.t) / (d / 1000) }
        }
        if meters >= nextKm {
            splits = TrainMath.splits(points)
            let km = Int(nextKm / 1000)
            if let split = splits.last {
                say("\(km) kilometre\(km == 1 ? "" : "s"). Split \(spokenPace(split)). Average \(spokenPace(movingSeconds / (meters / 1000))).")
            }
            SoundFX.shared.play(.coin)
            nextKm += 1000
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in Log.warning("Run GPS error: \(error.localizedDescription)", category: "train") }
    }

    private func say(_ text: String) {
        guard voiceCues else { return }
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.52
        u.voice = AVSpeechSynthesisVoice(language: "en-GB")
        speech.speak(u)
    }

    private func spokenPace(_ s: Double) -> String {
        guard s.isFinite, s > 0 else { return "unknown" }
        let m = Int(s) / 60, sec = Int(s) % 60
        return "\(m) minute\(m == 1 ? "" : "s") \(sec)"
    }
}
