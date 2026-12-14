import Foundation

/// Evolution data from Resources/Data/creatures.json.
struct CreatureCatalog: Codable, Sendable {
    struct Stage: Codable, Sendable, Hashable, Identifiable {
        var id: String
        var name: String
        var stage: Int
        var sprite: String
        var dex: String
    }

    struct Line: Codable, Sendable, Hashable, Identifiable {
        var id: String
        var theme: String
        var blurb: String
        var color: String
        var stages: [Stage]
    }

    var version: Int
    var stageXP: [Int]
    var lines: [Line]

    func line(_ id: String) -> Line? { lines.first { $0.id == id } }

    static func load(bundle: Bundle = .main) -> CreatureCatalog {
        guard let url = bundle.url(forResource: "creatures", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(CreatureCatalog.self, from: data) else {
            Log.error("creatures.json missing or invalid; using built-in fallback", category: "creature")
            return .fallback
        }
        return catalog
    }

    static let fallback = CreatureCatalog(version: 0, stageXP: [0, 600, 2500, 8000], lines: [
        Line(id: "mind", theme: "Mind", blurb: "Planning, uni, learning.", color: "purple",
             stages: [Stage(id: "wickling", name: "Wickling", stage: 1, sprite: "creature_wickling", dex: "")]),
        Line(id: "body", theme: "Body", blurb: "Gym, jogging, movement, sleep.", color: "green",
             stages: [Stage(id: "pebblit", name: "Pebblit", stage: 1, sprite: "creature_pebblit", dex: "")]),
        Line(id: "spark", theme: "Spark", blurb: "Music, making things, fun.", color: "rose",
             stages: [Stage(id: "fuzzlet", name: "Fuzzlet", stage: 1, sprite: "creature_fuzzlet", dex: "")]),
    ])
}

enum CreatureStat: String, Codable, Sendable, CaseIterable {
    case mind, body, spark, bond

    /// RPG skill names (the raw values stay for saved data and the vault).
    var label: String {
        switch self {
        case .mind: "Study"
        case .body: "Fitness"
        case .spark: "Craft"
        case .bond: "Spirit"
        }
    }

    var short: String {
        switch self {
        case .mind: "INT"
        case .body: "STR"
        case .spark: "CRE"
        case .bond: "SPR"
        }
    }
}

/// The creature's saved state. Never loses progress (CLAUDE.md §6.2): XP only goes up.
struct CreatureState: Codable, Sendable, Equatable {
    var lineID: String
    var nickname: String?
    var hatchedAt: Date
    var xp: [CreatureStat: Int]
    /// Highest stage reached (evolutions are permanent).
    var stage: Int
    var evolutionLog: [Evolution]

    struct Evolution: Codable, Sendable, Equatable {
        var date: Date
        var from: String
        var to: String
    }

    init(lineID: String, nickname: String? = nil, hatchedAt: Date = Date()) {
        self.lineID = lineID
        self.nickname = nickname
        self.hatchedAt = hatchedAt
        self.xp = Dictionary(uniqueKeysWithValues: CreatureStat.allCases.map { ($0, 0) })
        self.stage = 1
        self.evolutionLog = []
    }

    var totalXP: Int { xp.values.reduce(0, +) }

    func xp(_ stat: CreatureStat) -> Int { xp[stat] ?? 0 }
}

/// Pure creature rules: XP awards and evolution checks (unit-tested).
enum CreatureRules {
    /// XP for saving a capture. Bond for every capture; the themed stat on top.
    static func xp(for kind: CaptureKind) -> [CreatureStat: Int] {
        var out: [CreatureStat: Int] = [.bond: 2]
        switch kind {
        case .deadline: out[.mind] = 8
        case .task, .event, .note: out[.mind] = 4
        case .idea: out[.spark] = 5; out[.mind] = 2
        case .songIdea: out[.spark] = 8
        case .place, .food: out[.spark] = 4
        case .workout: out[.body] = 10
        case .journal: out[.bond] = 5
        case .person: out[.bond] = 4
        case .expense: out[.mind] = 2
        }
        return out
    }

    /// Finishing a deadline/task: Mind, with an early bonus.
    static func xpForCompleting(kind: CaptureKind, due: Date?, now: Date = Date()) -> [CreatureStat: Int] {
        guard kind == .deadline || kind == .task else { return [.bond: 1] }
        var mind = kind == .deadline ? 20 : 6
        if let due, now < due {
            let daysEarly = now.distance(to: due) / 86_400
            if daysEarly >= 1 { mind += kind == .deadline ? 10 : 2 }
        }
        return [.mind: mind, .bond: 1]
    }

    /// The stage this much XP qualifies for (1-based, capped by the line's stages).
    static func stage(forTotalXP total: Int, thresholds: [Int], stageCount: Int) -> Int {
        var stage = 1
        for (i, t) in thresholds.enumerated() where i > 0 && total >= t {
            stage = i + 1
        }
        return min(max(1, stage), max(1, stageCount))
    }

    /// Applies XP. Returns the new state and the evolution (if one happened).
    static func apply(_ award: [CreatureStat: Int], to state: CreatureState, catalog: CreatureCatalog, now: Date = Date()) -> (CreatureState, CreatureState.Evolution?) {
        var s = state
        for (stat, amount) in award where amount > 0 {
            s.xp[stat, default: 0] += amount
        }
        guard let line = catalog.line(s.lineID) else { return (s, nil) }
        let target = stage(forTotalXP: s.totalXP, thresholds: catalog.stageXP, stageCount: line.stages.count)
        guard target > s.stage else { return (s, nil) }
        let from = line.stages.first { $0.stage == s.stage }?.name ?? "?"
        let to = line.stages.first { $0.stage == target }?.name ?? "?"
        let evo = CreatureState.Evolution(date: now, from: from, to: to)
        s.stage = target
        s.evolutionLog.append(evo)
        return (s, evo)
    }

    /// Progress (0...1) towards the next stage, nil at the final stage.
    static func progressToNextStage(_ state: CreatureState, catalog: CreatureCatalog) -> Double? {
        let t = catalog.stageXP
        guard state.stage < t.count, let line = catalog.line(state.lineID), state.stage < line.stages.count else { return nil }
        let lo = t[state.stage - 1], hi = t[state.stage]
        guard hi > lo else { return nil }
        return min(1, max(0, Double(state.totalXP - lo) / Double(hi - lo)))
    }
}

/// How the creature feels right now. Never sad or dying (CLAUDE.md §1 principle 4).
enum CreatureMood: String, Sendable {
    case idle, happy, sleepy, hyped, lazy, studying

    var line: String {
        switch self {
        case .idle: "Just vibing."
        case .happy: "Feeling good!"
        case .sleepy: "Zzz… it's late, boss."
        case .hyped: "LET'S GOOO"
        case .lazy: "Haven't moved in ages… *dramatically flops over*"
        case .studying: "Focus mode. Shh."
        }
    }

    static func current(now: Date = Date(), lastCapture: Date?, hasDeadlineSoon: Bool) -> CreatureMood {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = NoteDate.timeZone
        let hour = c.component(.hour, from: now)
        if let lastCapture, now.timeIntervalSince(lastCapture) < 120 { return .hyped }
        if hour >= 1 && hour < 6 { return .sleepy }
        if hasDeadlineSoon { return .studying }
        if let lastCapture, now.timeIntervalSince(lastCapture) > 3 * 86_400 { return .lazy }
        return lastCapture == nil ? .idle : .happy
    }
}
