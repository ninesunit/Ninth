import Foundation
import Observation
import UIKit
import UserNotifications
import HealthKit
import EventKit
import Speech
import Metal
import Vision
import LocalAuthentication
import ActivityKit
import WidgetKit

/// Runs on the first launch of each new build (and on demand) and checks every
/// capability that FlareStore signing or iOS might block. Never crashes on a missing
/// entitlement: each check catches its own failure and reports it.
@MainActor
@Observable
final class CapabilityProbe {
    private(set) var lastRun: ProbeRun?
    private(set) var isRunning = false

    private let flags: FeatureFlags
    private let resultsURL = Paths.probe.appendingPathComponent("latest.json")
    private static let lastProbedBuildKey = "probe.lastProbedBuild"

    init(flags: FeatureFlags) {
        self.flags = flags
        lastRun = Self.loadSaved(from: resultsURL)
    }

    /// True when this build hasn't been probed yet.
    var isNewBuild: Bool {
        UserDefaults.standard.string(forKey: Self.lastProbedBuildKey) != BuildInfo.current.buildKey
    }

    @discardableResult
    func run(modelManager: ModelManager) async -> ProbeRun {
        isRunning = true
        defer { isRunning = false }
        Log.info("Capability check started on \(BuildInfo.current.display)", category: "probe")

        var results: [ProbeResult] = []
        results.append(device())
        results.append(memory())
        results.append(await notifications())
        results.append(appGroup())
        results.append(widgets())
        results.append(liveActivities())
        results.append(await health())
        results.append(calendar())
        results.append(speech())
        results.append(metal())
        results.append(textRecognition())
        results.append(faceID())
        results.append(iCloud())
        results.append(backgroundRefresh())
        results.append(model(modelManager))

        let run = ProbeRun(buildKey: BuildInfo.current.buildKey, date: Date(), results: results)
        lastRun = run
        save(run)
        UserDefaults.standard.set(BuildInfo.current.buildKey, forKey: Self.lastProbedBuildKey)
        SharedStore.defaults?.set(run.oneLineSummary, forKey: SharedStore.Key.probeSummary)
        WidgetCenter.shared.reloadAllTimelines()

        for r in results {
            let level: LogEntry.Level = r.status == .fail ? .warning : .info
            Log.log(level, "\(r.status.emoji) \(r.title): \(r.detail)", "probe")
        }
        Log.notice("Capability check done: \(run.oneLineSummary)", category: "probe")
        return run
    }

    // MARK: - Individual checks

    private func device() -> ProbeResult {
        let b = BuildInfo.current
        return ProbeResult(id: "device", title: "Device", status: .info,
                           detail: "\(b.deviceName) (\(b.deviceModel)), \(b.systemVersion), Ninth \(b.display)")
    }

    private func memory() -> ProbeResult {
        let m = MemorySnapshot.current()
        guard m.availableBytes > 0 else {
            return ProbeResult(id: "memory", title: "Memory limit", status: .info, detail: "Unknown on simulator. RAM \(DeviceStats.format(m.physicalBytes))")
        }
        // iPhone 15 (6 GB): default limit ≈ 3 GB; with increased-memory-limit it's higher.
        let limitGB = Double(m.estimatedLimitBytes) / 1_073_741_824
        let status: ProbeResult.Status = limitGB >= 2.5 ? .pass : .warn
        let hint = limitGB >= 3.2 ? "increased limit looks granted" : "default limit (increased-memory-limit probably not granted)"
        return ProbeResult(id: "memory", title: "Memory limit", status: status,
                           detail: String(format: "≈ %.2f GB for Ninth — %@. %@", limitGB, hint, m.summary))
    }

    private func notifications() async -> ProbeResult {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return ProbeResult(id: "notifications", title: "Notifications", status: .pass, detail: "Allowed")
        case .denied:
            return ProbeResult(id: "notifications", title: "Notifications", status: .fail, detail: "Denied — turn on in Settings › Ninth › Notifications")
        case .notDetermined:
            return ProbeResult(id: "notifications", title: "Notifications", status: .warn, detail: "Not asked yet — tap “Allow notifications” below")
        @unknown default:
            return ProbeResult(id: "notifications", title: "Notifications", status: .warn, detail: "Unknown status")
        }
    }

    private func appGroup() -> ProbeResult {
        guard let url = SharedStore.containerURL else {
            return ProbeResult(id: "appGroup", title: "App Group (widgets ↔ app)", status: .fail,
                               detail: "Not granted by signing. Widgets will still show, but can't read Ninth's data.")
        }
        let testFile = url.appendingPathComponent("probe.txt")
        do {
            let stamp = "\(Date().timeIntervalSince1970)"
            try stamp.write(to: testFile, atomically: true, encoding: .utf8)
            let back = try String(contentsOf: testFile, encoding: .utf8)
            SharedStore.defaults?.set(Date(), forKey: SharedStore.Key.lastAppOpen)
            return ProbeResult(id: "appGroup", title: "App Group (widgets ↔ app)", status: back == stamp ? .pass : .warn,
                               detail: back == stamp ? "Shared container works" : "Container exists but read-back differed")
        } catch {
            return ProbeResult(id: "appGroup", title: "App Group (widgets ↔ app)", status: .fail, detail: "Container exists but not writable: \(error.localizedDescription)")
        }
    }

    private func widgets() -> ProbeResult {
        guard let defaults = SharedStore.defaults else {
            return ProbeResult(id: "widgets", title: "Widget", status: .warn, detail: "Can't tell without App Group. Add the Ninth widget to your home screen and check it shows.")
        }
        if let date = defaults.object(forKey: SharedStore.Key.lastWidgetRender) as? Date {
            return ProbeResult(id: "widgets", title: "Widget", status: .pass, detail: "Widget last drew itself \(date.formatted(.relative(presentation: .named)))")
        }
        return ProbeResult(id: "widgets", title: "Widget", status: .warn, detail: "Not seen yet — add the Ninth widget to your home screen, then re-run")
    }

    private func liveActivities() -> ProbeResult {
        guard flags.isOn(.liveActivities) else {
            return ProbeResult(id: "liveActivities", title: "Live Activities", status: .info, detail: "Turned off by feature flag")
        }
        let info = ActivityAuthorizationInfo()
        return ProbeResult(id: "liveActivities", title: "Live Activities", status: info.areActivitiesEnabled ? .pass : .warn,
                           detail: info.areActivitiesEnabled ? "Enabled — try “Test Live Activity” below" : "Disabled in Settings › Ninth")
    }

    private func health() async -> ProbeResult {
        guard flags.isOn(.healthProbe) else {
            return ProbeResult(id: "health", title: "Apple Health", status: .info, detail: "Turned off by feature flag")
        }
        guard HKHealthStore.isHealthDataAvailable() else {
            return ProbeResult(id: "health", title: "Apple Health", status: .fail, detail: "Health data not available on this device")
        }
        // Asking for the request status never shows a prompt, but fails if the
        // HealthKit entitlement wasn't kept by the signing service.
        let store = HKHealthStore()
        let types: Set<HKObjectType> = [HKQuantityType(.stepCount), HKObjectType.workoutType()]
        do {
            let status = try await store.statusForAuthorizationRequest(toShare: [], read: types)
            let detail = switch status {
            case .shouldRequest: "Entitlement OK — permission not asked yet (Phase 4 asks)"
            case .unnecessary: "Entitlement OK — permission already handled"
            default: "Entitlement OK — status unknown"
            }
            return ProbeResult(id: "health", title: "Apple Health", status: .pass, detail: detail)
        } catch {
            return ProbeResult(id: "health", title: "Apple Health", status: .fail,
                               detail: "Blocked: \(error.localizedDescription). Body features will use manual input instead.")
        }
    }

    private func calendar() -> ProbeResult {
        let status = EKEventStore.authorizationStatus(for: .event)
        let detail: String
        let s: ProbeResult.Status
        switch status {
        case .fullAccess, .authorized: (s, detail) = (.pass, "Full access")
        case .writeOnly: (s, detail) = (.warn, "Write-only — Ninth needs read access for classes")
        case .denied, .restricted: (s, detail) = (.fail, "Denied — enable in Settings › Ninth › Calendars")
        case .notDetermined: (s, detail) = (.info, "Not asked yet (Phase 2 asks)")
        @unknown default: (s, detail) = (.info, "Unknown")
        }
        return ProbeResult(id: "calendar", title: "Calendar", status: s, detail: detail)
    }

    private func speech() -> ProbeResult {
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let recognizer else {
            return ProbeResult(id: "speech", title: "On-device speech", status: .fail, detail: "No English recognizer")
        }
        return ProbeResult(id: "speech", title: "On-device speech", status: recognizer.supportsOnDeviceRecognition ? .pass : .warn,
                           detail: recognizer.supportsOnDeviceRecognition ? "On-device transcription supported" : "Only server-based recognition available")
    }

    private func metal() -> ProbeResult {
        guard let device = MTLCreateSystemDefaultDevice() else {
            return ProbeResult(id: "metal", title: "GPU (Metal)", status: .fail, detail: "No Metal device — model will run on CPU (slow)")
        }
        let apple8 = device.supportsFamily(.apple8)
        return ProbeResult(id: "metal", title: "GPU (Metal)", status: .pass,
                           detail: "\(device.name)\(apple8 ? ", Apple8 family" : ""), recommended working set \(DeviceStats.format(device.recommendedMaxWorkingSetSize))")
    }

    private func textRecognition() -> ProbeResult {
        // Render a known phrase and read it back with Vision OCR.
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 480, height: 120))
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 480, height: 120))
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 56), .foregroundColor: UIColor.black]
            ("NINTH 2026" as NSString).draw(at: CGPoint(x: 24, y: 24), withAttributes: attrs)
        }
        guard let cgImage = image.cgImage else {
            return ProbeResult(id: "ocr", title: "Text recognition (OCR)", status: .warn, detail: "Couldn't render test image")
        }
        // Small image, so running Vision inline takes ~100 ms.
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let handler = VNImageRequestHandler(cgImage: cgImage)
        do {
            try handler.perform([request])
        } catch {
            return ProbeResult(id: "ocr", title: "Text recognition (OCR)", status: .fail, detail: "Vision failed: \(error.localizedDescription)")
        }
        let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
        let ok = text.uppercased().contains("NINTH")
        return ProbeResult(id: "ocr", title: "Text recognition (OCR)", status: ok ? .pass : .warn, detail: ok ? "Read “\(text)”" : "Read “\(text)” (expected NINTH 2026)")
    }

    private func faceID() -> ProbeResult {
        let context = LAContext()
        var error: NSError?
        let ok = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        let kind = context.biometryType == .faceID ? "Face ID" : (context.biometryType == .touchID ? "Touch ID" : "none")
        return ProbeResult(id: "faceID", title: "Face ID lock", status: ok ? .pass : .warn,
                           detail: ok ? "\(kind) available" : "Unavailable: \(error?.localizedDescription ?? "unknown")")
    }

    private func iCloud() -> ProbeResult {
        let signedIn = FileManager.default.ubiquityIdentityToken != nil
        return ProbeResult(id: "icloud", title: "iCloud Drive (for the vault)", status: signedIn ? .pass : .info,
                           detail: signedIn ? "Signed in. Vault is picked via Files in Phase 1, no entitlement needed." : "No iCloud identity visible to the app (normal for re-signed apps). Vault access via the Files picker should still work — Phase 1 checks this.")
    }

    private func backgroundRefresh() -> ProbeResult {
        switch UIApplication.shared.backgroundRefreshStatus {
        case .available: ProbeResult(id: "bgRefresh", title: "Background refresh", status: .pass, detail: "Available")
        case .denied: ProbeResult(id: "bgRefresh", title: "Background refresh", status: .warn, detail: "Off for Ninth (Settings › General › Background App Refresh)")
        case .restricted: ProbeResult(id: "bgRefresh", title: "Background refresh", status: .warn, detail: "Restricted (Low Power Mode or Screen Time)")
        @unknown default: ProbeResult(id: "bgRefresh", title: "Background refresh", status: .info, detail: "Unknown")
        }
    }

    private func model(_ manager: ModelManager) -> ProbeResult {
        if let info = manager.loadedInfo {
            let speed = manager.lastStats.map { String(format: ", %.1f tok/s", $0.generationTokensPerSecond) } ?? ""
            return ProbeResult(id: "model", title: "Local AI model", status: .pass, detail: "Loaded \(info.description)\(speed)")
        }
        if manager.installedFiles.isEmpty {
            return ProbeResult(id: "model", title: "Local AI model", status: .warn, detail: "Not downloaded yet — open AI Lab")
        }
        return ProbeResult(id: "model", title: "Local AI model", status: .info,
                           detail: "Downloaded (\(manager.installedFiles.map(\.lastPathComponent).joined(separator: ", "))), not loaded — open AI Lab to test")
    }

    // MARK: - Persistence

    private func save(_ run: ProbeRun) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(run).write(to: resultsURL, options: .atomic)
        } catch {
            Log.error("Couldn't save probe results: \(error.localizedDescription)", category: "probe")
        }
    }

    private static func loadSaved(from url: URL) -> ProbeRun? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(ProbeRun.self, from: data)
    }

    // MARK: - Actions

    func requestNotifications() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            Log.notice("Notification permission: \(granted ? "granted" : "declined")", category: "probe")
        } catch {
            Log.error("Notification permission request failed: \(error.localizedDescription)", category: "probe")
        }
    }

    func sendTestNotification() async {
        let content = UNMutableNotificationContent()
        content.title = "Ninth"
        content.body = "Oi, it's me. Notifications work lah 👋"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: "probe.test.\(UUID().uuidString)", content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
            Log.notice("Test notification scheduled (5s)", category: "probe")
        } catch {
            Log.error("Test notification failed: \(error.localizedDescription)", category: "probe")
        }
    }

    func startTestLiveActivity() {
        guard flags.isOn(.liveActivities) else { return }
        let attributes = ProbeActivityAttributes(title: "Ninth test")
        let state = ProbeActivityAttributes.ContentState(label: "Test countdown", endsAt: Date().addingTimeInterval(120))
        do {
            _ = try Activity.request(attributes: attributes, content: .init(state: state, staleDate: Date().addingTimeInterval(180)))
            Log.notice("Live Activity started (2 min)", category: "probe")
        } catch {
            Log.error("Live Activity failed: \(error.localizedDescription)", category: "probe")
        }
    }
}
