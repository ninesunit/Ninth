import Foundation
import GRDB
import Observation
import WidgetKit

/// Owns the creature: picks the starter, awards XP, records evolutions.
/// App state lives in Application Support (the DB wins for app-only state, CLAUDE.md
/// §8.2); a readable snapshot is mirrored to the vault at Ninth/Creature/.
@MainActor
@Observable
final class CreatureStore {
    let catalog: CreatureCatalog
    private(set) var state: CreatureState?
    /// Set when an evolution just happened, so Home can celebrate. Cleared by the UI.
    var pendingEvolution: CreatureState.Evolution?
    private(set) var lastXPGain: (award: [CreatureStat: Int], at: Date)?
    private(set) var lastCaptureAt: Date?
    /// Set when the hero levels up, so Home can celebrate. Cleared by the UI.
    var pendingLevelUp: Int?
    /// The hero's look (pixel RPG). Saved in UserDefaults; backed up with app settings.
    var look: HeroLook {
        didSet { saveLook() }
    }
    private(set) var heroCreated: Bool
    private(set) var quests: [HeroMath.Quest] = []
    private(set) var achievements: [HeroMath.Achievement] = []
    var hasClassesToday = false

    private let fileURL = Paths.applicationSupport.appendingPathComponent("creature.json")
    /// XP history for recaps and insights.
    var db: AppDatabase?
    private let vault: VaultStore

    init(vault: VaultStore, catalog: CreatureCatalog = .load()) {
        self.vault = vault
        self.catalog = catalog
        self.state = Self.loadState(from: fileURL)
        self.lastCaptureAt = UserDefaults.standard.object(forKey: "creature.lastCapture") as? Date
        if let data = UserDefaults.standard.data(forKey: "hero.look"), let l = try? JSONDecoder().decode(HeroLook.self, from: data) {
            self.look = l
        } else {
            self.look = HeroLook()
        }
        self.heroCreated = UserDefaults.standard.bool(forKey: "hero.created")
    }

    /// True once the hero exists (old creature saves keep their XP and get a hero on next launch).
    var hasStarter: Bool { state != nil && heroCreated }

    // MARK: Hero (RPG)

    var totalXP: Int { state?.totalXP ?? 0 }
    var level: Int { HeroMath.level(forXP: totalXP) }
    var levelProgress: Double { HeroMath.progress(forXP: totalXP) }
    var title: String { HeroMath.title(forLevel: level) }
    func skillLevel(_ stat: CreatureStat) -> Int { HeroMath.skillLevel(forXP: state?.xp(stat) ?? 0) }
    var unlockedGear: Set<String> { HeroMath.unlockedGear(xp: state?.xp ?? [:]) }
    /// Appearance code for Live Activities (they draw the same hero).
    var spriteCode: String { look.code }

    func startHero(name: String, look: HeroLook) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if var s = state {
            s.lineID = "hero"
            s.nickname = trimmed.isEmpty ? s.nickname : trimmed
            state = s
        } else {
            state = CreatureState(lineID: "hero", nickname: trimmed.isEmpty ? "Nines" : trimmed)
        }
        self.look = look
        heroCreated = true
        UserDefaults.standard.set(true, forKey: "hero.created")
        Log.notice("Hero created", category: "creature")
        save()
    }

    func rename(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var s = state else { return }
        s.nickname = trimmed
        state = s
        save()
    }

    private func saveLook() {
        // Drop gear that isn't unlocked (e.g. after a restore) — never crashes, just hides it.
        if let data = try? JSONEncoder().encode(look) { UserDefaults.standard.set(data, forKey: "hero.look") }
        SharedStore.defaults?.set(look.code, forKey: SharedStore.Key.creatureSprite)
    }

    /// Recomputes quests + achievements from recorded XP events and pays out finished quests once.
    func refreshQuests(now: Date = Date()) async {
        guard let db, state != nil else { return }
        let cal = HeroMath.calendar
        let dayStart = cal.startOfDay(for: now)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? dayStart
        let all: [XPEvent] = (try? await db.writer.read { db in try XPEvent.order(Column("date")).fetchAll(db) }) ?? []
        let events = all.map { HeroMath.Event(date: $0.date, reason: $0.reason, amount: $0.amount) }
        let week = events.filter { $0.date >= weekStart }
        let today = week.filter { $0.date >= dayStart }
        let qs = HeroMath.quests(day: now, todayEvents: today, weekEvents: week, hasClassesToday: hasClassesToday)
        quests = qs
        achievements = HeroMath.achievements(HeroMath.lifetime(events, level: level))
        var claimed = Set(UserDefaults.standard.stringArray(forKey: "hero.claimed") ?? [])
        var newlyDone: [HeroMath.Quest] = []
        for q in qs where q.done {
            let key = HeroMath.claimKey(q, day: now)
            if claimed.insert(key).inserted { newlyDone.append(q) }
        }
        guard !newlyDone.isEmpty else { return }
        UserDefaults.standard.set(Array(claimed.sorted().suffix(300)), forKey: "hero.claimed")
        for q in newlyDone {
            award([q.stat: q.reward], reason: "quest \(q.id)", refresh: false)
            lastQuestDone = q.title
        }
        SoundFX.shared.play(.questDone)
        achievements = HeroMath.achievements(HeroMath.lifetime(events, level: level))
    }

    /// Title of the last quest that paid out (Home shows a toast). Cleared by the UI.
    var lastQuestDone: String?

    var line: CreatureCatalog.Line? { state.flatMap { catalog.line($0.lineID) } }

    var currentStage: CreatureCatalog.Stage? {
        guard let state, let line else { return nil }
        return line.stages.first { $0.stage == state.stage } ?? line.stages.first
    }

    var displayName: String {
        state?.nickname?.isEmpty == false ? state!.nickname! : (currentStage?.name ?? "Ninth")
    }

    var progressToNext: Double? { state.flatMap { CreatureRules.progressToNextStage($0, catalog: catalog) } }

    // MARK: Actions

    func chooseStarter(_ lineID: String, nickname: String?) {
        guard state == nil, catalog.line(lineID) != nil else { return }
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines)
        state = CreatureState(lineID: lineID, nickname: (trimmed?.isEmpty ?? true) ? nil : trimmed)
        Log.notice("Starter chosen: \(lineID)", category: "creature")
        save()
    }

    func award(_ xp: [CreatureStat: Int], reason: String, isCapture: Bool = false, refresh: Bool = true) {
        guard let current = state else { return }
        let before = HeroMath.level(forXP: current.totalXP)
        let (next, evolution) = CreatureRules.apply(xp, to: current, catalog: catalog)
        state = next
        let after = HeroMath.level(forXP: next.totalXP)
        if after > before, heroCreated {
            pendingLevelUp = after
            Log.notice("Level up! \(before) → \(after)", category: "creature")
            Task { await appendLevelLog(after) }
        }
        lastXPGain = (xp, Date())
        if isCapture {
            lastCaptureAt = Date()
            UserDefaults.standard.set(lastCaptureAt, forKey: "creature.lastCapture")
        }
        if let evolution {
            pendingEvolution = evolution
            Log.notice("Evolution! \(evolution.from) → \(evolution.to)", category: "creature")
            Task { await appendEvolutionLog(evolution) }
        }
        Log.info("XP +\(xp.values.reduce(0, +)) (\(reason)) → total \(next.totalXP)", category: "creature")
        if let db {
            let events = xp.filter { $0.value > 0 }.map { XPEvent(date: Date(), stat: $0.key.rawValue, amount: $0.value, reason: reason) }
            Task {
                _ = try? await db.writer.write { db in for e in events { var x = e; try x.insert(db) } }
                if refresh { await self.refreshQuests() }
            }
        }
        save()
    }

    /// Petting gives a little Bond, at most once every 10 minutes.
    func pet() {
        let key = "creature.lastPet"
        let last = UserDefaults.standard.object(forKey: key) as? Date ?? .distantPast
        guard Date().timeIntervalSince(last) > 600 else { return }
        UserDefaults.standard.set(Date(), forKey: key)
        award([.bond: 1], reason: "pet")
    }

    func mood(hasDeadlineSoon: Bool) -> CreatureMood {
        CreatureMood.current(lastCapture: lastCaptureAt, hasDeadlineSoon: hasDeadlineSoon)
    }

    // MARK: Persistence

    private func save() {
        guard let state else { return }
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            enc.dateEncodingStrategy = .iso8601
            try enc.encode(state).write(to: fileURL, options: .atomic)
        } catch {
            Log.error("Couldn't save creature: \(error.localizedDescription)", category: "creature")
        }
        SharedStore.defaults?.set(heroCreated ? look.code : currentStage?.sprite, forKey: SharedStore.Key.creatureSprite)
        SharedStore.defaults?.set(displayName, forKey: SharedStore.Key.creatureName)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await writeVaultSnapshot() }
    }

    private static func loadState(from url: URL) -> CreatureState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(CreatureState.self, from: data)
    }

    /// Ninth/Creature/state.md — human-readable, and what the desktop pet could read later.
    private func writeVaultSnapshot() async {
        guard let state else { return }
        if heroCreated {
            var note = MarkdownNote()
            note["type"] = "hero_state"
            note["name"] = displayName
            note["level"] = "\(level)"
            note["title"] = title
            note["look"] = look.code
            for stat in CreatureStat.allCases { note["xp_\(stat.rawValue)"] = "\(state.xp(stat))" }
            note["updated"] = NoteDate.format(Date(), includeTime: true)
            let skills = CreatureStat.allCases.map { "- \($0.label): level \(skillLevel($0)) (\(state.xp($0)) XP)" }.joined(separator: "\n")
            note.body = """
            # \(displayName)

            Level \(level) \(title).

            \(skills)

            Written by Ninth — edits here are overwritten. The real state lives in the app.

            """
            try? await vault.io.writeText(note.serialized(), to: "Ninth/Creature/state.md")
            return
        }
        guard let stage = currentStage, let line else { return }
        var note = MarkdownNote()
        note["type"] = "creature_state"
        note["line"] = line.id
        note["form"] = stage.id
        note["stage"] = "\(state.stage)"
        note["name"] = displayName
        for stat in CreatureStat.allCases { note["xp_\(stat.rawValue)"] = "\(state.xp(stat))" }
        note["updated"] = NoteDate.format(Date(), includeTime: true)
        note.body = """
        # \(displayName)

        \(stage.name), stage \(state.stage) of the \(line.theme) line. \(stage.dex)

        Written by Ninth — edits here are overwritten. The real state lives in the app.

        """
        do {
            try await vault.io.writeText(note.serialized(), to: "Ninth/Creature/state.md")
        } catch {
            Log.warning("Couldn't write creature snapshot: \(error.localizedDescription)", category: "creature")
        }
    }

    private func appendLevelLog(_ level: Int) async {
        let line = "- \(NoteDate.format(Date(), includeTime: true)): reached **level \(level)** (\(HeroMath.title(forLevel: level)))\n"
        try? await vault.io.append(line, to: "Ninth/Creature/Level log.md", header: "# Level log\n\n")
    }

    private func appendEvolutionLog(_ e: CreatureState.Evolution) async {
        let line = "- \(NoteDate.format(e.date, includeTime: true)): \(e.from) evolved into **\(e.to)**\n"
        try? await vault.io.append(line, to: "Ninth/Creature/Evolution log.md", header: "# Evolution log\n\n")
    }
}
