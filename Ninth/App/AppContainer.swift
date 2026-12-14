import Foundation
import Observation

/// Dependency container, passed through the SwiftUI Environment.
@MainActor
@Observable
final class AppContainer {
    let flags: FeatureFlags
    let models: ModelManager
    let probe: CapabilityProbe
    let vault: VaultStore
    let index: ItemIndex
    let creature: CreatureStore
    let calendar: CalendarService
    let capture: CaptureService

    private(set) var isRefreshing = false

    init() {
        let flags = FeatureFlags()
        self.flags = flags
        self.models = ModelManager(flags: flags)
        self.probe = CapabilityProbe(flags: flags)
        let vault = VaultStore()
        self.vault = vault
        let index = ItemIndex()
        self.index = index
        let creature = CreatureStore(vault: vault)
        self.creature = creature
        self.calendar = CalendarService()
        self.capture = CaptureService(vault: vault, creature: creature, index: index)
    }

    /// Runs when the app becomes active: vault layout, index, calendar (+ bridge), briefing.
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await vault.prepare()
        await calendar.refresh(vault: vault, importBridge: flags.isOn(.calendarBridge))
        await index.refresh(vault: vault)
        await scheduleBriefing()
    }

    func scheduleBriefing() async {
        guard flags.isOn(.morningBriefing) else { return }
        let day = Briefing.nextBriefingDay()
        let input = Briefing.Input(
            day: day,
            events: calendar.upcoming.filter { !$0.isAllDay }.map { e -> (title: String, start: Date, location: String?) in
                (title: e.title, start: e.start, location: e.location)
            },
            due: index.dueSoon(within: 7).compactMap { item -> (title: String, due: Date, kind: CaptureKind)? in
                guard let due = item.due else { return nil }
                return (title: item.title, due: due, kind: item.kind)
            },
            creatureName: creature.hasStarter ? creature.displayName : nil
        )
        await Briefing.scheduleNext(input: input)
    }

    /// Collects everything for a bug report.
    func makeBugReport(whatHappened: String, feature: String, steps: String) -> BugReport {
        Log.file.flush()
        let extra = """
        - Vault: \(vault.statusSummary)
        - Items indexed: \(index.items.count) (\(index.openItems.count) open), inbox \(index.inbox.count)
        - Calendar: \(calendar.statusText), \(calendar.upcoming.count) upcoming, bridge "\(calendar.bridgeCalendarName)"
        - Creature: \(creature.state.map { "\($0.lineID) stage \($0.stage), \($0.totalXP) XP" } ?? "not hatched")
        """
        return BugReport(
            build: BuildInfo.current,
            createdAt: Date(),
            whatHappened: whatHappened,
            feature: feature,
            steps: steps,
            probe: probe.lastRun?.results ?? [],
            modelStatus: models.statusSummary + "\n\n## App state\n\n" + extra,
            memory: MemorySnapshot.current(),
            thermal: "\(DeviceStats.thermalStateDescription)\(DeviceStats.isLowPowerMode ? ", Low Power Mode" : "")",
            flags: flags.summary,
            previousSessionNote: CrashBreadcrumbs.shared.previousSessionNote,
            logs: Log.buffer.snapshot(last: 200)
        )
    }
}
