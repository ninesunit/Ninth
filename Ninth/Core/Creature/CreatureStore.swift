import Foundation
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

    private let fileURL = Paths.applicationSupport.appendingPathComponent("creature.json")
    /// XP history for recaps and insights.
    var db: AppDatabase?
    private let vault: VaultStore

    init(vault: VaultStore, catalog: CreatureCatalog = .load()) {
        self.vault = vault
        self.catalog = catalog
        self.state = Self.loadState(from: fileURL)
        self.lastCaptureAt = UserDefaults.standard.object(forKey: "creature.lastCapture") as? Date
    }

    var hasStarter: Bool { state != nil }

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

    func award(_ xp: [CreatureStat: Int], reason: String, isCapture: Bool = false) {
        guard let current = state else { return }
        let (next, evolution) = CreatureRules.apply(xp, to: current, catalog: catalog)
        state = next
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
            Task { _ = try? await db.writer.write { db in for e in events { var x = e; try x.insert(db) } } }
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
        SharedStore.defaults?.set(currentStage?.sprite, forKey: SharedStore.Key.creatureSprite)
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
        guard let state, let stage = currentStage, let line else { return }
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

    private func appendEvolutionLog(_ e: CreatureState.Evolution) async {
        let line = "- \(NoteDate.format(e.date, includeTime: true)): \(e.from) evolved into **\(e.to)**\n"
        try? await vault.io.append(line, to: "Ninth/Creature/Evolution log.md", header: "# Evolution log\n\n")
    }
}
