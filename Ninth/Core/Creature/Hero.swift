import Foundation

/// Pixel life RPG: Nines is the hero. Levels, skills, quests and achievements are all
/// *derived* from XP events Ninth already records automatically — nothing to tick off.
enum HeroMath {
    // MARK: Levels

    /// Total XP needed to reach `level` (level 1 = 0). Each level costs 60 + 25·(n-1) more.
    static func xpToReach(level: Int) -> Int {
        let n = max(1, level) - 1
        return 60 * n + 25 * n * (n - 1) / 2
    }

    static func level(forXP xp: Int) -> Int {
        var l = 1
        while xpToReach(level: l + 1) <= xp { l += 1 }
        return l
    }

    /// Progress 0...1 inside the current level.
    static func progress(forXP xp: Int) -> Double {
        let l = level(forXP: xp)
        let lo = xpToReach(level: l), hi = xpToReach(level: l + 1)
        return Double(xp - lo) / Double(max(1, hi - lo))
    }

    /// Skills level on a gentler curve (a quarter of the overall XP curve).
    static func skillLevel(forXP xp: Int) -> Int { level(forXP: xp * 4 / 3) }

    static func title(forLevel l: Int) -> String {
        switch l {
        case ..<3: "Rookie"
        case 3..<6: "Apprentice"
        case 6..<10: "Adventurer"
        case 10..<15: "Veteran"
        case 15..<22: "Hero"
        case 22..<30: "Champion"
        case 30..<40: "Legend"
        default: "Mythic"
        }
    }

    // MARK: Gear (unlocks from skill levels — new stuff keeps coming for years)

    struct GearUnlock: Sendable, Identifiable, Hashable {
        var id: String
        var name: String
        var stat: CreatureStat?   // nil = overall level
        var level: Int
    }

    static let gear: [GearUnlock] = [
        GearUnlock(id: "glasses", name: "Study glasses", stat: .mind, level: 3),
        GearUnlock(id: "dumbbell", name: "Iron dumbbell", stat: .body, level: 3),
        GearUnlock(id: "headphones", name: "Headphones", stat: .spark, level: 3),
        GearUnlock(id: "scarf", name: "Friendship scarf", stat: .bond, level: 3),
        GearUnlock(id: "book", name: "Spellbook", stat: .mind, level: 6),
        GearUnlock(id: "guitar", name: "Guitar", stat: .spark, level: 6),
        GearUnlock(id: "cape", name: "Hero cape", stat: nil, level: 10),
        GearUnlock(id: "crown", name: "Crown", stat: nil, level: 20),
    ]

    static func unlockedGear(xp: [CreatureStat: Int]) -> Set<String> {
        let total = xp.values.reduce(0, +)
        return Set(gear.filter { g in
            if let s = g.stat { return skillLevel(forXP: xp[s] ?? 0) >= g.level }
            return level(forXP: total) >= g.level
        }.map(\.id))
    }

    // MARK: Event classification (from XPEvent.reason strings)

    enum Kind: String, Sendable { case classAttended, workout, run, steps, capture, done, doneDeadline, focus, make, flashcard, food, other }

    struct Event: Sendable, Hashable {
        var date: Date
        var reason: String
        var amount: Int = 0
    }

    /// What a reason means, plus a number it carries (classes, km, steps, minutes).
    static func classify(_ reason: String) -> (Kind, Double) {
        let r = reason.lowercased()
        func firstNumber() -> Double {
            let scanner = r.split(whereSeparator: { !"0123456789.".contains($0) }).first.map(String.init) ?? ""
            return Double(scanner) ?? 1
        }
        if r.hasSuffix("attended") { return (.classAttended, firstNumber()) }
        if r.hasPrefix("run ") { return (.run, firstNumber()) }
        if r.hasPrefix("gym ") || r.hasPrefix("workout ") { return (.workout, 1) }
        if r.hasSuffix(" steps") { return (.steps, firstNumber()) }
        if r.hasPrefix("capture ") {
            if r.hasSuffix("song_idea") || r.hasSuffix(" idea") { return (.make, 1) }
            return (.capture, 1)
        }
        if r == "done deadline" { return (.doneDeadline, 1) }
        if r.hasPrefix("done ") { return (.done, 1) }
        if r.hasPrefix("focus ") { return (.focus, firstNumber()) }
        if r == "riff recorded" { return (.make, 1) }
        if r == "flashcard" { return (.flashcard, 1) }
        if r.contains("food spot") { return (.food, 1) }
        return (.other, 0)
    }

    // MARK: Quests

    struct Quest: Sendable, Identifiable, Hashable {
        var id: String
        var title: String
        var detail: String
        var symbol: String
        var stat: CreatureStat
        var progress: Double
        var goal: Double
        var reward: Int
        var isWeekly: Bool
        var done: Bool { progress >= goal }
        var fraction: Double { min(1, progress / max(goal, 1)) }
    }

    struct QuestTemplate: Sendable {
        var id: String, title: String, detail: String, symbol: String, stat: CreatureStat, goal: Double, reward: Int
        var measure: @Sendable ([Event]) -> Double
    }

    static func total(_ events: [Event], _ kinds: Set<Kind>, max useMax: Bool = false) -> Double {
        let values = events.compactMap { e -> Double? in
            let (k, n) = classify(e.reason)
            return kinds.contains(k) ? n : nil
        }
        return useMax ? (values.max() ?? 0) : values.reduce(0, +)
    }

    static func count(_ events: [Event], _ kinds: Set<Kind>) -> Double {
        Double(events.filter { kinds.contains(classify($0.reason).0) }.count)
    }

    static let dailyPool: [QuestTemplate] = [
        QuestTemplate(id: "move", title: "Get moving", detail: "Any gym session, run or workout", symbol: "figure.run", stat: .body, goal: 1, reward: 20) { HeroMath.count($0, [.workout, .run]) },
        QuestTemplate(id: "steps", title: "Walk it out", detail: "6,000 steps (Health counts them)", symbol: "shoeprints.fill", stat: .body, goal: 6000, reward: 15) { HeroMath.total($0, [.steps], max: true) },
        QuestTemplate(id: "braindump", title: "Brain dump", detail: "Capture 3 things", symbol: "brain.head.profile", stat: .bond, goal: 3, reward: 12) { HeroMath.count($0, [.capture, .make]) },
        QuestTemplate(id: "focus", title: "Deep focus", detail: "25 minutes of focus", symbol: "timer", stat: .mind, goal: 25, reward: 15) { HeroMath.total($0, [.focus]) },
        QuestTemplate(id: "clear", title: "Clear one", detail: "Finish any task or deadline", symbol: "checkmark.seal.fill", stat: .mind, goal: 1, reward: 12) { HeroMath.count($0, [.done, .doneDeadline]) },
        QuestTemplate(id: "make", title: "Make something", detail: "A riff, song idea or idea", symbol: "guitars.fill", stat: .spark, goal: 1, reward: 12) { HeroMath.count($0, [.make]) },
        QuestTemplate(id: "cards", title: "Card shark", detail: "Review 10 flashcards", symbol: "rectangle.on.rectangle.angled", stat: .mind, goal: 10, reward: 12) { HeroMath.count($0, [.flashcard]) },
    ]

    static let classQuest = QuestTemplate(id: "class", title: "Show up", detail: "Attend today's classes", symbol: "graduationcap.fill", stat: .mind, goal: 1, reward: 15) { HeroMath.total($0, [.classAttended]) }

    static let weeklyPool: [QuestTemplate] = [
        QuestTemplate(id: "w-train", title: "Training arc", detail: "3 workouts or runs this week", symbol: "dumbbell.fill", stat: .body, goal: 3, reward: 60) { HeroMath.count($0, [.workout, .run]) },
        QuestTemplate(id: "w-km", title: "Road trip", detail: "Run 10 km this week", symbol: "map.fill", stat: .body, goal: 10, reward: 60) { HeroMath.total($0, [.run]) },
        QuestTemplate(id: "w-deadlines", title: "Deadline slayer", detail: "Finish 3 tasks or deadlines", symbol: "flag.checkered", stat: .mind, goal: 3, reward: 50) { HeroMath.count($0, [.done, .doneDeadline]) },
        QuestTemplate(id: "w-make", title: "Studio time", detail: "3 riffs or ideas", symbol: "music.note", stat: .spark, goal: 3, reward: 50) { HeroMath.count($0, [.make]) },
        QuestTemplate(id: "w-food", title: "Food explorer", detail: "Try a food spot", symbol: "fork.knife", stat: .spark, goal: 1, reward: 40) { HeroMath.count($0, [.food]) },
    ]

    /// Deterministic pick: 3 daily quests (plus "Show up" on class days) and 2 weekly ones.
    static func quests(day: Date, todayEvents: [Event], weekEvents: [Event], hasClassesToday: Bool) -> [Quest] {
        let cal = calendar
        let dayIndex = cal.ordinality(of: .day, in: .era, for: day) ?? 0
        let weekIndex = dayIndex / 7
        func rotate<T>(_ a: [T], _ seed: Int, _ n: Int) -> [T] {
            guard !a.isEmpty else { return [] }
            return (0..<min(n, a.count)).map { a[(seed + $0) % a.count] }
        }
        var daily = [dailyPool[0]]                         // "Get moving" every day
        for t in rotate(Array(dailyPool.dropFirst()), dayIndex, 6) where daily.count < 3 && !daily.contains(where: { $0.id == t.id }) {
            daily.append(t)
        }
        if hasClassesToday { daily.insert(classQuest, at: 0) }
        var weekly: [QuestTemplate] = []
        for t in rotate(weeklyPool, weekIndex, 5) where weekly.count < 2 && !weekly.contains(where: { $0.id == t.id }) {
            weekly.append(t)
        }
        return daily.map { make($0, todayEvents, false) } + weekly.map { make($0, weekEvents, true) }
    }

    private static func make(_ t: QuestTemplate, _ events: [Event], _ weekly: Bool) -> Quest {
        Quest(id: t.id, title: t.title, detail: t.detail, symbol: t.symbol, stat: t.stat,
              progress: t.measure(events), goal: t.goal, reward: t.reward, isWeekly: weekly)
    }

    /// Unique claim key so each quest pays out once per day / week.
    static func claimKey(_ q: Quest, day: Date) -> String {
        let cal = calendar
        if q.isWeekly {
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: day)
            return "w\(c.yearForWeekOfYear ?? 0)-\(c.weekOfYear ?? 0):\(q.id)"
        }
        return "\(NoteDate.format(day, includeTime: false)):\(q.id)"
    }

    // MARK: Achievements

    struct Achievement: Sendable, Identifiable, Hashable {
        var id: String
        var title: String
        var detail: String
        var symbol: String
        var unlocked: Bool
    }

    struct Lifetime: Sendable {
        var level = 1
        var classes = 0.0, workouts = 0.0, runs = 0.0, km = 0.0, longestRun = 0.0
        var captures = 0.0, nightCaptures = 0.0, earlyBirds = 0.0, deadlines = 0.0
        var focusMinutes = 0.0, makes = 0.0, flashcards = 0.0, foods = 0.0, maxSteps = 0.0, quests = 0.0
    }

    static func lifetime(_ events: [Event], level: Int) -> Lifetime {
        var l = Lifetime(level: level)
        let cal = calendar
        for e in events {
            let (k, n) = classify(e.reason)
            switch k {
            case .classAttended: l.classes += n
            case .workout: l.workouts += 1
            case .run: l.runs += 1; l.km += n; l.longestRun = max(l.longestRun, n)
            case .steps: l.maxSteps = max(l.maxSteps, n)
            case .capture, .make:
                l.captures += 1
                if k == .make { l.makes += 1 }
                let h = cal.component(.hour, from: e.date)
                if h >= 1 && h < 5 { l.nightCaptures += 1 }
                if h >= 5 && h < 7 { l.earlyBirds += 1 }
            case .doneDeadline: l.deadlines += 1
            case .done: break
            case .focus: l.focusMinutes += n
            case .flashcard: l.flashcards += 1
            case .food: l.foods += 1
            case .other: if e.reason.hasPrefix("quest ") { l.quests += 1 }
            }
        }
        return l
    }

    static func achievements(_ l: Lifetime) -> [Achievement] {
        func a(_ id: String, _ t: String, _ d: String, _ s: String, _ ok: Bool) -> Achievement { Achievement(id: id, title: t, detail: d, symbol: s, unlocked: ok) }
        return [
            a("first-steps", "First Steps", "Reach level 2", "star.fill", l.level >= 2),
            a("iron-will", "Iron Will", "10 workouts", "dumbbell.fill", l.workouts >= 10),
            a("road-runner", "Road Runner", "Run 50 km total", "figure.run", l.km >= 50),
            a("10k", "Double Digits", "A single 10 km run", "medal.fill", l.longestRun >= 10),
            a("step-master", "Step Master", "15,000 steps in a day", "shoeprints.fill", l.maxSteps >= 15_000),
            a("scholar", "Scholar", "Attend 50 classes", "graduationcap.fill", l.classes >= 50),
            a("slayer", "Deadline Slayer", "Finish 20 deadlines", "flag.checkered", l.deadlines >= 20),
            a("monk", "Focus Monk", "10 hours of focus", "timer", l.focusMinutes >= 600),
            a("brain-dump", "Second Brain", "100 captures", "brain.head.profile", l.captures >= 100),
            a("bard", "Bard", "25 riffs or song ideas", "guitars.fill", l.makes >= 25),
            a("night-owl", "Night Owl", "5 captures between 1 and 5 am", "moon.stars.fill", l.nightCaptures >= 5),
            a("early-bird", "Early Bird", "5 captures before 7 am", "sunrise.fill", l.earlyBirds >= 5),
            a("foodie", "Foodie", "10 food spots", "fork.knife", l.foods >= 10),
            a("card-shark", "Card Shark", "200 flashcards", "rectangle.on.rectangle.angled", l.flashcards >= 200),
            a("questor", "Questor", "Complete 30 quests", "scroll.fill", l.quests >= 30),
            a("veteran", "Veteran", "Reach level 10", "shield.fill", l.level >= 10),
            a("legend", "Legend", "Reach level 30", "crown.fill", l.level >= 30),
        ]
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = NoteDate.timeZone
        c.firstWeekday = 2
        return c
    }
}
