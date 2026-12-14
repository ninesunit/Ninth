import Foundation
import Observation
import AVFoundation
import CoreLocation
import UserNotifications
import GRDB

/// Focus mode (CLAUDE.md §7.8): study/making/gaming timer, creature waits with you, XP.
@MainActor
@Observable
final class FocusService {
    enum Kind: String, CaseIterable, Identifiable { case study, make, gaming; var id: String { rawValue }
        var label: String { switch self { case .study: "Study"; case .make: "Make / music"; case .gaming: "Gaming" } }
        var stat: CreatureStat { switch self { case .study: .mind; case .make: .spark; case .gaming: .spark } }
    }

    private(set) var running: (kind: Kind, start: Date, end: Date, subject: String?)?
    private(set) var lastCompleted: Double?

    private let db: AppDatabase
    private let creature: CreatureStore
    private let rules: RuleEngine
    private let flags: FeatureFlags

    init(db: AppDatabase, creature: CreatureStore, rules: RuleEngine, flags: FeatureFlags) {
        self.db = db
        self.creature = creature
        self.rules = rules
        self.flags = flags
    }

    func start(minutes: Int, kind: Kind, subject: String?) async {
        let start = Date(), end = start.addingTimeInterval(Double(minutes) * 60)
        running = (kind, start, end, subject)
        let c = UNMutableNotificationContent()
        c.title = "Focus done 🎉"
        c.body = "\(minutes) minutes of \(kind.label.lowercased()). Come collect your XP."
        c.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus.end", content: c,
                                                                                trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes) * 60, repeats: false)))
        LiveActivities.start(kind: .focus, title: "\(kind.label) focus", subtitle: subject ?? "\(minutes) min", start: start, end: end,
                             sprite: creature.currentStage?.sprite ?? "", accent: LiveActivities.accentHex(for: creature.line?.color ?? ""),
                             enabled: flags.isOn(.liveActivities))
        Log.info("Focus started: \(minutes) min \(kind.rawValue)", category: "focus")
    }

    /// Ends the session (early or on time) and records it. Partial sessions still count.
    func finish() async {
        guard let r = running else { return }
        running = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["focus.end"])
        LiveActivities.end(kind: .focus)
        let minutes = min(Date(), r.end).timeIntervalSince(r.start) / 60
        lastCompleted = minutes
        guard minutes >= 1 else { return }
        let session = FocusSession(start: r.start, minutes: minutes, kind: r.kind.rawValue, subjectCode: r.subject)
        _ = try? await db.writer.write { db in var s = session; try s.insert(db) }
        creature.award([r.kind.stat: max(1, Int(minutes / 5)), .bond: 1], reason: "focus \(Int(minutes)) min")
        await rules.handle(.focusDone)
    }

    var remaining: TimeInterval? { running.map { max(0, $0.end.timeIntervalSinceNow) } }
}

/// Music corner (CLAUDE.md §7.8): hum/riff recorder → Music/Riffs/*.m4a + a song-idea note.
@MainActor
@Observable
final class RiffRecorder: NSObject {
    private(set) var isRecording = false
    private(set) var level: Float = 0
    private(set) var lastSaved: String?
    private var recorder: AVAudioRecorder?
    private var meterTask: Task<Void, Never>?
    private var startedAt: Date?

    private let vault: VaultStore
    private let creature: CreatureStore

    init(vault: VaultStore, creature: CreatureStore) {
        self.vault = vault
        self.creature = creature
    }

    func start() async {
        guard await AVAudioApplication.requestRecordPermission() else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("riff-\(UUID().uuidString).m4a")
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
                                           AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.isMeteringEnabled = true
            r.record()
            recorder = r
            startedAt = Date()
            isRecording = true
            meterTask = Task { [weak self] in
                while let self, self.isRecording, !Task.isCancelled {
                    self.recorder?.updateMeters()
                    self.level = max(0, min(1, ((self.recorder?.averagePower(forChannel: 0) ?? -60) + 50) / 50))
                    try? await Task.sleep(for: .milliseconds(80))
                }
            }
        } catch {
            Log.error("Riff recorder failed: \(error)", category: "music")
        }
    }

    /// Stops and saves into the vault with a song-idea note linking the audio.
    func stop(title: String, tags: String) async {
        guard let r = recorder else { return }
        r.stop()
        isRecording = false
        meterTask?.cancel()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let seconds = Int(Date().timeIntervalSince(startedAt ?? Date()))
        let stamp = NoteDate.format(Date(), includeTime: true).replacingOccurrences(of: ":", with: "")
        let name = FileNames.sanitize(title.isEmpty ? "Riff \(stamp)" : title)
        let audioPath = "Music/Riffs/\(name) \(stamp).m4a"
        do {
            let data = try Data(contentsOf: r.url)
            let dest = await vault.io.url(audioPath)
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
            var note = MarkdownNote()
            note["ninth_id"] = NinthID.make()
            note["type"] = "song_idea"
            note["created"] = NoteDate.format(Date(), includeTime: true)
            note["length_seconds"] = "\(seconds)"
            if !tags.isEmpty { note.setList("tags", tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }) }
            note.body = "# \(name)\n\n![[\((audioPath as NSString).lastPathComponent)]]\n"
            lastSaved = try await vault.io.createNote(note, folder: "Music/Ideas", title: name)
            creature.award([.spark: 8, .bond: 1], reason: "riff recorded")
            try? FileManager.default.removeItem(at: r.url)
        } catch {
            Log.error("Saving riff failed: \(error)", category: "music")
        }
        recorder = nil
    }
}

/// "When I get home, remind me…" (CLAUDE.md §7.8). Uses UNLocationNotificationTrigger, which
/// only needs When-In-Use permission.
@MainActor
@Observable
final class PlacesReminders: NSObject, CLLocationManagerDelegate {
    struct Saved: Codable, Hashable { var name: String; var latitude: Double; var longitude: Double }

    private(set) var savedPlaces: [Saved] = []
    private(set) var authorization: CLAuthorizationStatus = .notDetermined
    private let manager = CLLocationManager()
    private var pendingCapture: ((CLLocation?) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        authorization = manager.authorizationStatus
        if let d = UserDefaults.standard.data(forKey: "places.saved"), let s = try? JSONDecoder().decode([Saved].self, from: d) { savedPlaces = s }
    }

    func requestPermission() { manager.requestWhenInUseAuthorization() }

    /// Saves the current location under a name ("home", "campus").
    func saveCurrent(as name: String) async -> Bool {
        if manager.authorizationStatus == .notDetermined { requestPermission() }
        let loc: CLLocation? = await withCheckedContinuation { c in
            pendingCapture = { c.resume(returning: $0) }
            manager.requestLocation()
        }
        guard let loc else { return false }
        savedPlaces.removeAll { $0.name.lowercased() == name.lowercased() }
        savedPlaces.append(Saved(name: name.lowercased(), latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude))
        if let d = try? JSONEncoder().encode(savedPlaces) { UserDefaults.standard.set(d, forKey: "places.saved") }
        return true
    }

    /// Schedules a one-time "on arrival" reminder. Returns false if the place isn't saved.
    func remind(_ text: String, whenArrivingAt name: String) async -> Bool {
        guard let p = savedPlaces.first(where: { $0.name == name.lowercased() }) else { return false }
        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude), radius: 150, identifier: "place.\(name).\(UUID().uuidString)")
        region.notifyOnEntry = true
        region.notifyOnExit = false
        let c = UNMutableNotificationContent()
        c.title = "You're at \(name)"
        c.body = text
        c.sound = .default
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: region.identifier, content: c,
                                                                                   trigger: UNLocationNotificationTrigger(region: region, repeats: false)))
            return true
        } catch {
            Log.error("Location reminder failed: \(error)", category: "places")
            return false
        }
    }

    /// "when I get home remind me to X" → ("home", "X")
    nonisolated static func parse(_ text: String) -> (place: String, task: String)? {
        let lower = text.lowercased()
        guard let re = try? NSRegularExpression(pattern: "when i (?:get|arrive|reach|am)(?: to| at| back)? (home|campus|uni|the gym|gym|work)[ ,]+(?:remind me to |remind me |to )?(.+)"),
              let m = re.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let p = Range(m.range(at: 1), in: lower), let t = Range(m.range(at: 2), in: lower) else { return nil }
        var place = String(lower[p]).replacingOccurrences(of: "the ", with: "")
        if place == "uni" { place = "campus" }
        return (place, String(lower[t]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)))
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        Task { @MainActor in
            self.pendingCapture?(CLLocation(latitude: c.latitude, longitude: c.longitude))
            self.pendingCapture = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.pendingCapture?(nil); self.pendingCapture = nil }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.authorization = status }
    }
}
