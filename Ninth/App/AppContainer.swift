import Foundation
import Observation
import UserNotifications

/// Dependency container, passed through the SwiftUI Environment.
@MainActor
@Observable
final class AppContainer {
    let flags: FeatureFlags
    let models: ModelManager
    let probe: CapabilityProbe
    let db: AppDatabase
    let vault: VaultStore
    let index: ItemIndex
    let creature: CreatureStore
    let calendar: CalendarService
    let capture: CaptureService
    let indexer: NoteIndexer
    let search: BrainSearch
    let ask: AskNinth
    let journal: JournalService
    let uni: UniStore
    let body: BodyStore
    let life: FoodMoneyStore
    let rules: RuleEngine
    let addons: AddonStore
    let library: AddonLibrary
    let modules = ModuleStore()
    let voice = NyxVoice()
    let focus: FocusService
    let riffs: RiffRecorder
    let places: PlacesReminders
    let eat: EatFinder
    let persistence: PersistenceService
    let uniImporter: UniImporter
    let gym: GymStore
    let runs: RunTracker
    let updates = UpdateService()

    /// One container for the app and its intents (Siri/Shortcuts run in the app process).
    static let shared = AppContainer()

    private(set) var isRefreshing = false
    private(set) var lastUniImport: UniImporter.Report?
    private(set) var lastRefresh: Date?

    init() {
        let flags = FeatureFlags()
        self.flags = flags
        let models = ModelManager(flags: flags)
        self.models = models
        self.probe = CapabilityProbe(flags: flags)
        let db = AppDatabase.makeShared()
        self.db = db
        let vault = VaultStore()
        self.vault = vault
        let index = ItemIndex()
        self.index = index
        let creature = CreatureStore(vault: vault)
        creature.db = db
        self.creature = creature
        let calendar = CalendarService()
        self.calendar = calendar
        let capture = CaptureService(vault: vault, creature: creature, index: index, models: models)
        self.capture = capture
        self.indexer = NoteIndexer(db: db)
        let search = BrainSearch(db: db)
        self.search = search
        self.ask = AskNinth(models: models, search: search, vault: vault)
        self.journal = JournalService(db: db, vault: vault, models: models)
        let uni = UniStore(db: db, calendar: calendar, vault: vault, index: index, creature: creature, models: models)
        self.uni = uni
        self.body = BodyStore(db: db, creature: creature, calendar: calendar, flags: flags)
        let life = FoodMoneyStore(db: db, vault: vault, creature: creature, models: models)
        self.life = life
        let rules = RuleEngine(vault: vault, creature: creature, models: models)
        self.rules = rules
        let addonStore = AddonStore(vault: vault, db: db, creature: creature)
        self.addons = addonStore
        self.library = AddonLibrary(vault: vault, store: addonStore)
        self.focus = FocusService(db: db, creature: creature, rules: rules, flags: flags)
        self.riffs = RiffRecorder(vault: vault, creature: creature)
        let places = PlacesReminders()
        self.places = places
        self.eat = EatFinder(life: life)
        self.persistence = PersistenceService(db: db, vault: vault)
        self.uniImporter = UniImporter(db: db, uni: uni, capture: capture)
        self.gym = GymStore(db: db, vault: vault, creature: creature, rules: rules, flags: flags)
        self.runs = RunTracker(db: db, vault: vault, creature: creature, rules: rules, flags: flags)

        // Captures feed the other modules.
        capture.onSaved = { draft, _ in
            if draft.kind == .expense, let amount = draft.amount {
                await life.recordCapturedSpend(amount: NSDecimalNumber(decimal: amount).doubleValue, label: draft.title)
            }
            if draft.kind == .place {
                await life.savePlace(Place(name: draft.title, notes: draft.text))
            }
            if draft.kind == .workout { await rules.handle(.workout) }
            await rules.handle(.capture(draft.kind))
            if let location = PlacesReminders.parse(draft.text) {
                _ = await places.remind(location.task, whenArrivingAt: location.place)
            }
        }
        capture.onCompleted = { item in
            if item.kind == .deadline { await rules.handle(.deadlineDone) }
        }
    }

    /// Runs when the app becomes active (rate-limited to once a minute unless forced).
    func refresh(force: Bool = false) async {
        guard !isRefreshing else { return }
        if !force, let last = lastRefresh, Date().timeIntervalSince(last) < 60 { return }
        isRefreshing = true
        defer { isRefreshing = false; lastRefresh = Date() }
        await vault.prepare()
        if vault.isLinked {
            models.vaultModelsDir = await vault.io.url(PersistenceService.modelsFolder)
            if persistence.isFreshInstall { await persistence.restoreIfNeeded() }
            await models.moveModelsToVault()
        } else {
            models.vaultModelsDir = nil
        }
        await calendar.refresh(vault: vault, importBridge: flags.isOn(.calendarBridge))
        await index.refresh(vault: vault)
        _ = await indexer.sync(io: vault.io)
        await rules.reload()
        await uni.reload()
        await uni.autoAddSubjectsFromCalendar()
        lastUniImport = await uniImporter.run()
        await ClassChangeWatcher.check(upcoming: calendar.upcoming) { [uni] title in uni.subject(matching: title) != nil }
        creature.hasClassesToday = calendar.todaysEvents.contains { uni.subject(matching: $0.title) != nil }
        await uni.syncAttendance()
        await body.reload()
        if body.authorized { await body.sync() }
        await life.reload()
        await addons.reload()
        await library.autoUpdateIfDue()
        await voice.installFromVault(vault)
        await journal.refreshOnThisDay()
        await journal.refreshInsights()
        await journal.writeDailyRecapIfDue()
        _ = await journal.writeWeeklyReviewIfDue()
        await creature.refreshQuests()
        await scheduleBriefing()
        updateNextClassActivity()
        if !index.items.isEmpty { persistence.markHasLocalData() }
        if flags.isOn(.updateCheck) { await updates.check() }
    }

    /// App going to the background: back up to the vault, schedule tomorrow's briefing.
    func didEnterBackground() async {
        await scheduleBriefing()
        await persistence.backupIfDue()
    }

    /// Briefing times (minutes after midnight), editable in Settings.
    var morningBriefingMinutes: Int {
        get { UserDefaults.standard.object(forKey: "briefing.morning") as? Int ?? 8 * 60 }
        set { UserDefaults.standard.set(newValue, forKey: "briefing.morning") }
    }
    var nightBriefingMinutes: Int {
        get { UserDefaults.standard.object(forKey: "briefing.night") as? Int ?? 21 * 60 + 30 }
        set { UserDefaults.standard.set(newValue, forKey: "briefing.night") }
    }

    private func briefingInput(day: Date) -> Briefing.Input {
        Briefing.Input(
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
    }

    func scheduleBriefing() async {
        if flags.isOn(.morningBriefing) {
            let m = morningBriefingMinutes
            let day = Briefing.nextBriefingDay(hour: m / 60, minute: m % 60)
            await Briefing.scheduleNext(input: briefingInput(day: day), at: m / 60, minute: m % 60)
        } else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Briefing.identifier])
        }
        if flags.isOn(.nightBriefing) {
            let n = nightBriefingMinutes
            let target = Briefing.nextNightTarget(hour: n / 60, minute: n % 60)
            await Briefing.scheduleNight(input: briefingInput(day: target), hour: n / 60, minute: n % 60)
        } else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Briefing.nightIdentifier])
        }
    }

    /// Next class within the hour → Live Activity countdown.
    func updateNextClassActivity() {
        guard let next = calendar.nextUp, next.start > Date(), next.start.timeIntervalSinceNow < 3600,
              uni.subject(matching: next.title) != nil || uni.activeSubjects.isEmpty else { return }
        guard !LiveActivities.isRunning(.nextClass) else { return }
        LiveActivities.start(kind: .nextClass, title: next.title, subtitle: next.location ?? "", start: Date(), end: next.start,
                             sprite: creature.spriteCode, accent: LiveActivities.accentHex(for: creature.line?.color ?? ""),
                             enabled: flags.isOn(.liveActivities))
    }

    /// Collects everything for a bug report.
    func makeBugReport(whatHappened: String, feature: String, steps: String) -> BugReport {
        Log.file.flush()
        let extra = """
        - Vault: \(vault.statusSummary)
        - Items indexed: \(index.items.count) (\(index.openItems.count) open), inbox \(index.inbox.count)
        - Calendar: \(calendar.statusText), \(calendar.upcoming.count) upcoming, bridge "\(calendar.bridgeCalendarName)"
        - Creature: \(creature.state.map { "\($0.lineID) stage \($0.stage), \($0.totalXP) XP" } ?? "not hatched")
        - Uni: \(uni.chapters.count) chapter(s), \(uni.activeSubjects.count) subject(s)
        - Body: Health \(body.authorized ? "connected" : "not connected"), \(body.days.count) days, \(body.workouts.count) workouts
        - Rules: \(rules.rules.count) (\(rules.errors.count) invalid), add-ons: \(addons.addons.count)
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
