import Foundation
import Observation

/// Dependency container, passed through the SwiftUI Environment.
/// Later phases add Vault, Database, Notifications, Creature… here.
@MainActor
@Observable
final class AppContainer {
    let flags: FeatureFlags
    let models: ModelManager
    let probe: CapabilityProbe

    init() {
        let flags = FeatureFlags()
        self.flags = flags
        self.models = ModelManager(flags: flags)
        self.probe = CapabilityProbe(flags: flags)
    }

    /// Collects everything for a bug report.
    func makeBugReport(whatHappened: String, feature: String, steps: String) -> BugReport {
        Log.file.flush()
        return BugReport(
            build: BuildInfo.current,
            createdAt: Date(),
            whatHappened: whatHappened,
            feature: feature,
            steps: steps,
            probe: probe.lastRun?.results ?? [],
            modelStatus: models.statusSummary,
            memory: MemorySnapshot.current(),
            thermal: "\(DeviceStats.thermalStateDescription)\(DeviceStats.isLowPowerMode ? ", Low Power Mode" : "")",
            flags: flags.summary,
            previousSessionNote: CrashBreadcrumbs.shared.previousSessionNote,
            logs: Log.buffer.snapshot(last: 200)
        )
    }
}
