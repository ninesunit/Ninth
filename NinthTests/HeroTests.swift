import XCTest
@testable import Ninth

final class HeroTests: XCTestCase {
    func testLevelCurve() {
        XCTAssertEqual(HeroMath.xpToReach(level: 1), 0)
        XCTAssertEqual(HeroMath.xpToReach(level: 2), 60)
        XCTAssertEqual(HeroMath.xpToReach(level: 3), 145)   // 60 + 85
        XCTAssertEqual(HeroMath.level(forXP: 0), 1)
        XCTAssertEqual(HeroMath.level(forXP: 59), 1)
        XCTAssertEqual(HeroMath.level(forXP: 60), 2)
        XCTAssertEqual(HeroMath.level(forXP: 145), 3)
        XCTAssertEqual(HeroMath.progress(forXP: 0), 0, accuracy: 0.001)
        XCTAssertEqual(HeroMath.progress(forXP: 30), 0.5, accuracy: 0.001)
        // Monotonic, and years of play still leave levels to earn.
        var last = 0
        for l in 1...60 { let x = HeroMath.xpToReach(level: l); XCTAssertGreaterThanOrEqual(x, last); last = x }
        XCTAssertLessThan(HeroMath.level(forXP: 20_000), 40)
        XCTAssertEqual(HeroMath.title(forLevel: 1), "Rookie")
        XCTAssertEqual(HeroMath.title(forLevel: 10), "Veteran")
    }

    func testGearUnlocks() {
        XCTAssertTrue(HeroMath.unlockedGear(xp: [:]).isEmpty)
        let gear = HeroMath.unlockedGear(xp: [.body: 200, .mind: 0, .spark: 0, .bond: 0])
        XCTAssertTrue(gear.contains("dumbbell"))
        XCTAssertFalse(gear.contains("glasses"))
    }

    func testClassifyReasons() {
        XCTAssertEqual(HeroMath.classify("2 class(es) attended").0, .classAttended)
        XCTAssertEqual(HeroMath.classify("2 class(es) attended").1, 2)
        XCTAssertEqual(HeroMath.classify("run 5.2 km").0, .run)
        XCTAssertEqual(HeroMath.classify("run 5.2 km").1, 5.2, accuracy: 0.001)
        XCTAssertEqual(HeroMath.classify("gym Push A").0, .workout)
        XCTAssertEqual(HeroMath.classify("workout running").0, .workout)
        XCTAssertEqual(HeroMath.classify("8200 steps").1, 8200)
        XCTAssertEqual(HeroMath.classify("capture deadline").0, .capture)
        XCTAssertEqual(HeroMath.classify("capture song_idea").0, .make)
        XCTAssertEqual(HeroMath.classify("done deadline").0, .doneDeadline)
        XCTAssertEqual(HeroMath.classify("done task").0, .done)
        XCTAssertEqual(HeroMath.classify("focus 25 min").1, 25)
        XCTAssertEqual(HeroMath.classify("new food spot").0, .food)
        XCTAssertEqual(HeroMath.classify("quest move").0, .other)
    }

    func testQuestsAreAutoTrackedAndStable() {
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [
            HeroMath.Event(date: day, reason: "gym Push A"),
            HeroMath.Event(date: day, reason: "capture task"),
            HeroMath.Event(date: day, reason: "1 class(es) attended"),
        ]
        let q1 = HeroMath.quests(day: day, todayEvents: events, weekEvents: events, hasClassesToday: true)
        let q2 = HeroMath.quests(day: day, todayEvents: events, weekEvents: events, hasClassesToday: true)
        XCTAssertEqual(q1.map(\.id), q2.map(\.id), "same day → same quests")
        XCTAssertEqual(q1.first?.id, "class")
        XCTAssertTrue(q1.first?.done ?? false)
        XCTAssertTrue(q1.contains { $0.id == "move" && $0.done })
        XCTAssertEqual(q1.filter { !$0.isWeekly }.count, 4)
        XCTAssertEqual(q1.filter(\.isWeekly).count, 2)
        XCTAssertEqual(Set(q1.map(\.id)).count, q1.count, "no duplicate quests")
        let noClass = HeroMath.quests(day: day, todayEvents: [], weekEvents: [], hasClassesToday: false)
        XCTAssertFalse(noClass.contains { $0.id == "class" })
        XCTAssertFalse(noClass.contains(where: \.done))
        // Claim keys differ per day for daily quests and are shared within a week for weekly ones.
        let move = q1.first { $0.id == "move" }!
        XCTAssertNotEqual(HeroMath.claimKey(move, day: day), HeroMath.claimKey(move, day: day.addingTimeInterval(86_400)))
    }

    func testAchievements() {
        var events: [HeroMath.Event] = []
        for _ in 0..<10 { events.append(.init(date: Date(), reason: "gym Legs")) }
        events.append(.init(date: Date(), reason: "run 10.4 km"))
        let a = HeroMath.achievements(HeroMath.lifetime(events, level: 2))
        XCTAssertTrue(a.first { $0.id == "iron-will" }!.unlocked)
        XCTAssertTrue(a.first { $0.id == "10k" }!.unlocked)
        XCTAssertTrue(a.first { $0.id == "first-steps" }!.unlocked)
        XCTAssertFalse(a.first { $0.id == "road-runner" }!.unlocked)
    }

    func testLookCodeRoundTrip() {
        let look = HeroLook(skin: 2, hair: "twintails", hairColor: 3, outfit: 4, top: "jacket", gear: ["cape", "guitar", "star", "dumbbell", "headphones", "glasses", "scarf", "book", "crown"])
        XCTAssertEqual(HeroLook(code: look.code), look)
        XCTAssertEqual(HeroLook(code: HeroLook().code), HeroLook())
        XCTAssertNil(HeroLook(code: "creature_wickling"))
        // Old hero codes (no outfit style) still decode; old JSON without new keys too.
        XCTAssertEqual(HeroLook(code: "hero:1|spiky|0|0|headphones")?.top, "dress")
        let old = try! JSONDecoder().decode(HeroLook.self, from: Data(#"{"skin":2,"hair":"spiky","hairColor":1,"outfit":3,"gear":[]}"#.utf8))
        XCTAssertEqual(old.skin, 2)
        for hair in HeroLook.hairStyles + ["spiky"] {
            for top in HeroLook.tops {
                let g = HeroSprite.grid(HeroLook(hair: hair, top: top))
                for ch in Set(g.joined()) where ch != "." { XCTAssertNotNil(HeroSprite.rgb(ch, HeroLook()), "\(hair)/\(top): no colour for \(ch)") }
            }
        }
        let grid = HeroSprite.grid(look)
        XCTAssertEqual(grid.count, HeroSprite.height)
        XCTAssertTrue(grid.allSatisfy { $0.count == HeroSprite.width })
        XCTAssertTrue(grid.joined().contains("o"), "outline drawn")
        for ch in Set(grid.joined()) where ch != "." { XCTAssertNotNil(HeroSprite.rgb(ch, look), "no colour for \(ch)") }
    }
}
