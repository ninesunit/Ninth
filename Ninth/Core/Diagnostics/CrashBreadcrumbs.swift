import Foundation
#if canImport(MetricKit)
import MetricKit
#endif

/// Detects sessions that didn't end cleanly and collects MetricKit crash diagnostics.
///
/// - A "session running" breadcrumb is written when the app becomes active and cleared
///   when it goes to the background. If it's still set at launch, the last session ended
///   while in the foreground: a crash, a jetsam kill (memory) or a force-quit.
/// - MetricKit delivers crash/hang reports from iOS on the next launch; they're written
///   to Documents/Logs/diagnostic-*.json and summarised in the log.
final class CrashBreadcrumbs: NSObject, @unchecked Sendable {
    static let shared = CrashBreadcrumbs()

    private let defaults = UserDefaults.standard
    private let runningKey = "breadcrumb.sessionRunning"
    private let lastBuildKey = "breadcrumb.lastBuild"
    private let lastFootprintKey = "breadcrumb.lastFootprint"
    private let lastActivityKey = "breadcrumb.lastActivity"

    /// Set on launch if the previous session did not end cleanly.
    private(set) var previousSessionEndedUnexpectedly = false
    private(set) var previousSessionNote: String?

    func start() {
        if defaults.bool(forKey: runningKey) {
            previousSessionEndedUnexpectedly = true
            let build = defaults.string(forKey: lastBuildKey) ?? "?"
            let footprint = UInt64(defaults.integer(forKey: lastFootprintKey))
            let activity = defaults.string(forKey: lastActivityKey) ?? "unknown"
            let note = "Last session (build \(build)) ended while open. Last activity: \(activity). Memory then: \(DeviceStats.format(footprint)). Could be a crash, an out-of-memory kill, or a force-quit."
            previousSessionNote = note
            Log.warning(note, category: "crash")
        }
        defaults.set(BuildInfo.current.display, forKey: lastBuildKey)

        #if canImport(MetricKit)
        MXMetricManager.shared.add(self)
        #endif
    }

    func markActive() {
        defaults.set(true, forKey: runningKey)
        recordFootprint()
    }

    func markBackground() {
        defaults.set(false, forKey: runningKey)
    }

    /// Call before risky work (e.g. model load) so a jetsam kill can be explained next launch.
    func note(activity: String) {
        defaults.set(activity, forKey: lastActivityKey)
        recordFootprint()
    }

    func recordFootprint() {
        defaults.set(Int(DeviceStats.footprint()), forKey: lastFootprintKey)
    }
}

#if canImport(MetricKit)
extension CrashBreadcrumbs: MXMetricManagerSubscriber {
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let crashes = payload.crashDiagnostics?.count ?? 0
            let hangs = payload.hangDiagnostics?.count ?? 0
            let cpu = payload.cpuExceptionDiagnostics?.count ?? 0
            let disk = payload.diskWriteExceptionDiagnostics?.count ?? 0
            Log.error("iOS diagnostic report: \(crashes) crash(es), \(hangs) hang(s), \(cpu) CPU, \(disk) disk", category: "crash")
            for crash in payload.crashDiagnostics ?? [] {
                let reason = crash.terminationReason ?? "?"
                let signal = crash.signal.map { "\($0)" } ?? "?"
                let exception = crash.exceptionType.map { "\($0)" } ?? "?"
                Log.error("Crash: signal \(signal), exception \(exception), reason \(reason), build \(crash.metaData.applicationBuildVersion)", category: "crash")
            }
            let stamp = Int(Date().timeIntervalSince1970)
            let url = Paths.logs.appendingPathComponent("diagnostic-\(stamp).json")
            try? payload.jsonRepresentation().write(to: url)
        }
    }
}
#endif
