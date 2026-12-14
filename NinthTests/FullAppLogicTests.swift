import XCTest
import GRDB
@testable import Ninth

final class UniMathTests: XCTestCase {
    func testAttendance() {
        let a = UniMath.attendance(attended: 8, held: 10, remaining: 10, minimum: 0.8)
        XCTAssertEqual(a.rate, 0.8, accuracy: 0.001)
        // 20 total → need 16; can reach 18 → can miss 2
        XCTAssertEqual(a.canMiss, 2)
        XCTAssertEqual(a.status, .fine)
        XCTAssertEqual(UniMath.attendance(attended: 7, held: 10, remaining: 2, minimum: 0.8).status, .below)
        XCTAssertEqual(UniMath.attendance(attended: 9, held: 10, remaining: 2, minimum: 0.8).canMiss, 1)
        XCTAssertEqual(UniMath.attendance(attended: 9, held: 10, remaining: 2, minimum: 0.8).status, .tight)
        XCTAssertEqual(UniMath.attendance(attended: 0, held: 0, remaining: 14, minimum: 0.8).status, .fine)
    }

    func testGradesAndNeeded() {
        let s = UniMath.summary([(weight: 20, score: 18, max: 20), (weight: 20, score: 30, max: 40), (weight: 60, score: nil, max: 100)])
        XCTAssertEqual(s.earned, 33, accuracy: 0.001)      // 18 + 15
        XCTAssertEqual(s.markedWeight, 40)
        XCTAssertEqual(s.remainingWeight, 60)
        XCTAssertEqual(s.currentAverage!, 82.5, accuracy: 0.001)
        XCTAssertEqual(s.projectedGrade, "A")
        XCTAssertEqual(UniMath.neededOnRemaining(s, target: 80)!, 78.333, accuracy: 0.01)
        XCTAssertEqual(UniMath.grade(for: 74.9), "B+")
        XCTAssertEqual(UniMath.grade(for: 39), "F")
        XCTAssertNil(UniMath.neededOnRemaining(UniMath.summary([(weight: 100, score: 50, max: 100)]), target: 80))
    }

    func testSpacedRepetition() {
        let now = Date(timeIntervalSince1970: 0)
        let first = UniMath.review(interval: 0, ease: 2.5, reps: 0, quality: 2, now: now)
        XCTAssertEqual(first.interval, 1); XCTAssertEqual(first.reps, 1)
        let second = UniMath.review(interval: first.interval, ease: first.ease, reps: first.reps, quality: 2, now: now)
        XCTAssertEqual(second.interval, 4)
        let third = UniMath.review(interval: second.interval, ease: second.ease, reps: second.reps, quality: 2, now: now)
        XCTAssertEqual(third.interval, 10, accuracy: 0.001)
        let forgot = UniMath.review(interval: 10, ease: 2.5, reps: 3, quality: 0, now: now)
        XCTAssertEqual(forgot.reps, 0)
        XCTAssertLessThan(forgot.interval, 0.01)
        XCTAssertEqual(forgot.ease, 2.3, accuracy: 0.001)
    }

    func testSubjectsFromCalendarTitles() {
        XCTAssertEqual(UniMath.subjectCode(in: "TSE2231 Lecture - CQAR1001"), "TSE2231")
        XCTAssertNil(UniMath.subjectCode(in: "Lunch with Aisyah"))
        XCTAssertEqual(UniMath.subjectName(from: "TSE2231 Lecture - Software Engineering", code: "TSE2231"), "Software Engineering")
        XCTAssertTrue(UniMath.isExam("DSA Final Exam"))
        XCTAssertFalse(UniMath.isExam("DSA assignment"))
        XCTAssertEqual(UniMath.bossHP(prepCaptures: 5, focusMinutes: 50), 40)
        XCTAssertEqual(UniMath.bossHP(prepCaptures: 50, focusMinutes: 0), 0)
    }

    func testHeuristicFlashcards() {
        let cards = UniStore.heuristicCards(from: "- Stack: LIFO data structure\nA queue is a FIFO structure\nrandom line")
        XCTAssertEqual(cards.count, 2)
        XCTAssertEqual(cards[0].0, "What is Stack?")
        XCTAssertEqual(cards[1].1, "a FIFO structure")
    }
}

final class BodyMoneyFoodTests: XCTestCase {
    func testReadiness() {
        XCTAssertEqual(BodyMath.readiness(lastSleep: 4, avgSleep: 7, workoutsLast3Days: 3, restingHR: 70, avgRestingHR: 60).level, .rest)
        XCTAssertEqual(BodyMath.readiness(lastSleep: 8, avgSleep: 7, workoutsLast3Days: 0, restingHR: nil, avgRestingHR: nil).level, .full)
        XCTAssertEqual(BodyMath.readiness(lastSleep: 6, avgSleep: 7, workoutsLast3Days: 1, restingHR: nil, avgRestingHR: nil).level, .light)
    }

    func testStepAndWorkoutXP() {
        XCTAssertEqual(BodyMath.stepXP(0), 0)
        XCTAssertEqual(BodyMath.stepXP(5_500), 10)
        XCTAssertEqual(BodyMath.stepXP(12_000), 25)
        let w = WorkoutRecord(uuid: "x", kind: "Run", start: Date(), minutes: 30, distanceKm: 4)
        XCTAssertEqual(BodyMath.xp(for: w)[.body], 25)
    }

    func testWeeklyWeightIsAveraged() {
        let t = BodyMath.weeklyAverages([(day: "2026-12-07", kg: 80), (day: "2026-12-08", kg: 82), (day: "2026-12-15", kg: 79)])
        XCTAssertEqual(t.count, 2)
        XCTAssertEqual(t[0].kg, 81, accuracy: 0.001)
    }

    func testJogWindowAvoidsRainAndEvents() {
        let now = NoteDate.parse("2026-12-14T06:00")!
        let f = (7...19).map { h in BodyMath.HourForecast(time: NoteDate.parse(String(format: "2026-12-14T%02d:00", h))!, tempC: h < 10 ? 26 : 33, rainChance: h == 7 ? 80 : 10) }
        let busy = [(NoteDate.parse("2026-12-14T08:00")!, NoteDate.parse("2026-12-14T10:00")!)]
        let w = BodyMath.bestJogWindow(forecast: f, busy: busy, now: now)
        XCTAssertNotNil(w)
        let hour = ReminderPlanner.calendar.component(.hour, from: w!.start)
        XCTAssertNotEqual(hour, 7)       // rainy
        XCTAssertFalse((7...9).contains(hour) && hour != 7 && hour < 10 && hour >= 8)  // busy 8-10
    }

    func testMoney() {
        XCTAssertEqual(MoneyMath.category(for: "Grab to campus"), "transport")
        XCTAssertEqual(MoneyMath.category(for: "Nasi lemak"), "food")
        XCTAssertEqual(MoneyMath.category(for: "random"), "other")
        XCTAssertEqual(MoneyMath.format(12), "12")
        XCTAssertEqual(MoneyMath.format(7.5), "7.50")
        XCTAssertEqual(MoneyMath.totalFromReceipt(["KEDAI KOPI", "Teh tarik 2.50", "Roti 1.80", "SUBTOTAL 4.30", "TOTAL RM 4.30", "Cash 10.00"]), 4.30)
        XCTAssertEqual(MoneyMath.totalFromReceipt(["Item 3.00", "Item 12.90"]), 12.90)
        let now = Date()
        XCTAssertGreaterThan(MoneyMath.safeToSpendToday(budget: 100, spentThisWeek: 0, now: now), 0)
        XCTAssertEqual(MoneyMath.safeToSpendToday(budget: 100, spentThisWeek: 150, now: now), 0)
    }

    func testFoodPicking() {
        let now = Date()
        let places = [
            Place(id: 1, name: "Fresh", price: 2, lastVisited: nil),
            Place(id: 2, name: "Recent", price: 2, lastVisited: now.addingTimeInterval(-86_400)),
            Place(id: 3, name: "Pricey", price: 4, lastVisited: nil),
        ]
        var f = FoodMoneyStore.PickFilters()
        f.maxPrice = 3
        f.notWithinDays = 7
        XCTAssertEqual(FoodMath.filter(places, f, now: now).map(\.name), ["Fresh"])
        XCTAssertEqual(FoodMath.weightedPick(places, now: now, random: 0).name, "Fresh")
        XCTAssertTrue(FoodMath.offlineMeals("eggs and rice").contains("Egg fried rice"))
    }
}

final class RuleParserTests: XCTestCase {
    func testParsesYAMLBlocksAndSkipsInvalid() {
        let md = """
        # Rules
        Some prose.
        ```yaml
        - trigger: workout
          action: notify
          text: Stretch for 5 minutes!
        - trigger: daily
          time: "21:30"
          action: notify
          text: Pack your bag
        - trigger: nonsense
          action: notify
          text: x
        ```
        ```js
        - trigger: workout
          action: notify
          text: not a rule (wrong block)
        ```
        """
        let (rules, errors) = RuleParser.parse(md)
        XCTAssertEqual(rules.count, 2)
        XCTAssertEqual(rules[0].trigger, .workout)
        XCTAssertEqual(rules[1].time, "21:30")
        XCTAssertEqual(errors.count, 1)
    }

    func testYAMLRoundTrip() {
        let r = Rule(trigger: .capture, captureType: .songIdea, action: .xp, text: "", amount: 7)
        let (parsed, _) = RuleParser.parse("```yaml\n\(r.yaml)\n```")
        XCTAssertEqual(parsed, [r])
    }

    func testSentences() {
        XCTAssertEqual(RuleParser.fromSentence("remind me to stretch after every jog")?.trigger, .workout)
        XCTAssertEqual(RuleParser.fromSentence("remind me to stretch after every jog")?.text, "Stretch")
        let daily = RuleParser.fromSentence("Every day at 9:30pm remind me to pack my bag")
        XCTAssertEqual(daily?.trigger, .daily)
        XCTAssertEqual(daily?.time, "21:30")
        XCTAssertEqual(daily?.text, "Pack my bag")
        XCTAssertNil(RuleParser.fromSentence("hello there"))
        XCTAssertEqual(RuleParser.clock(in: "at 7am"), "07:00")
        XCTAssertEqual(RuleParser.clock(in: "12am"), "00:00")
    }
}

final class BrainTests: XCTestCase {
    func testPlainTextAndRecord() {
        let md = "---\ntype: deadline\nsubject: DSA\ndue: 2026-12-18T17:00\n---\n# DSA assignment\n\nSee [[Aisyah|her]] notes and [link](https://x.y).\n- [ ] start <!-- hidden -->\n"
        let r = NoteIndexer.record(path: "Uni/Deadlines/DSA assignment.md", text: md, modified: 1)
        XCTAssertEqual(r.title, "DSA assignment")
        XCTAssertEqual(r.type, "deadline")
        XCTAssertEqual(r.subject, "DSA")
        XCTAssertNotNil(r.due)
        XCTAssertFalse(r.body.contains("[["))
        XCTAssertFalse(r.body.contains("hidden"))
        XCTAssertTrue(r.body.contains("Aisyah notes and link"))
        XCTAssertEqual(NoteIndexer.record(path: "Journal/2026-12-14.md", text: "hi", modified: 1).type, "journal")
        XCTAssertEqual(NoteDate.format(NoteIndexer.record(path: "Journal/2026-12-14.md", text: "hi", modified: 1).created!, includeTime: false), "2026-12-14")
    }

    func testChunks() {
        let r = NoteRecord(path: "a.md", title: "T", body: String(repeating: "word ", count: 100) + "\n\n" + String(repeating: "more ", count: 100), modified: 0, folder: "")
        let c = NoteIndexer.chunks(of: r)
        XCTAssertEqual(c.count, 2)
        XCTAssertTrue(c.allSatisfy { $0.hasPrefix("T: ") })
    }

    func testFTSPattern() {
        XCTAssertEqual(BrainSearch.ftsPattern("When is my DSA quiz?"), "\"dsa\"* OR \"quiz\"*")
        XCTAssertNil(BrainSearch.ftsPattern("is the"))
    }

    func testDatabaseAndKeywordSearch() async throws {
        let db = AppDatabase.makeEmpty()
        let notes = [
            NoteIndexer.record(path: "Uni/Deadlines/DSA quiz.md", text: "# DSA quiz\n\nQuiz 3 covers heaps and tries.", modified: 1),
            NoteIndexer.record(path: "Food/Places/Kopi place.md", text: "# Kopi place\n\nGreat teh tarik.", modified: 1),
        ]
        try await db.writer.write { d in for n in notes { try n.save(d) } }
        let hits = await BrainSearch(db: db).search("heaps")
        XCTAssertEqual(hits.first?.path, "Uni/Deadlines/DSA quiz.md")
        let count = try await db.reader.read { try NoteRecord.fetchCount($0) }
        XCTAssertEqual(count, 2)
    }

    func testCosine() {
        XCTAssertEqual(Embeddings.cosine([1, 0], [1, 0]), 1, accuracy: 0.0001)
        XCTAssertEqual(Embeddings.cosine([1, 0], [0, 1]), 0, accuracy: 0.0001)
        XCTAssertEqual(Embeddings.floats(Embeddings.data([1.5, -2])), [1.5, -2])
    }

    func testAskPromptHasCitations() {
        let msgs = AskNinth.buildMessages(system: "SYS", profile: "", today: "2026-12-14T09:00",
                                          passages: [(path: "a.md", title: "A", text: "alpha"), (path: "b.md", title: "B", text: "beta")],
                                          history: [], question: "Q?")
        XCTAssertEqual(msgs.first?.role, .system)
        XCTAssertTrue(msgs[0].content.contains("[1] A (a.md): alpha"))
        XCTAssertTrue(msgs[0].content.contains("[2] B (b.md): beta"))
        XCTAssertEqual(msgs.last?.content, "Q?")
        XCTAssertTrue(AskNinth.offlineAnswer(question: "x", passages: [], hasModel: false).contains("AI Lab"))
    }

    func testGrammarParsers() {
        XCTAssertEqual(Grammars.parseRoute("{\"type\": \"song_idea\"}"), .songIdea)
        XCTAssertNil(Grammars.parseRoute("{\"type\": \"pizza\"}"))
        XCTAssertNil(Grammars.parseRoute("not json"))
        let cards = Grammars.parseFlashcards("[{\"q\": \"What is a heap?\", \"a\": \"A tree\"}, {\"q\": \"x\", \"a\": \"\"}]")
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards[0].0, "What is a heap?")
    }

    func testRecapAndWeekly() {
        let f = JournalService.DayFacts(day: "2026-12-14", captures: ["task: a"], done: ["DSA"], xp: 30, steps: 6000, sleep: 7, workouts: [], spent: 12, focusMinutes: 30)
        let r = JournalService.templateRecap(f)
        XCTAssertTrue(r.contains("You finished DSA"))
        XCTAssertTrue(r.contains("+30 XP"))
        let w = JournalService.weeklyReview(name: "2026-W51", days: [f])
        XCTAssertTrue(w.contains("type: weekly_review"))
        XCTAssertTrue(w.contains("- DSA"))
        XCTAssertTrue(w.contains("RM12"))
    }

    func testInsightsNeedEnoughData() {
        XCTAssertTrue(InsightMath.all(days: [], workouts: [], xp: [], focus: [], spends: []).isEmpty)
    }
}

final class IntegrationParsingTests: XCTestCase {
    func testLocationReminderParsing() {
        let p = PlacesReminders.parse("When I get home remind me to charge my laptop.")
        XCTAssertEqual(p?.place, "home")
        XCTAssertEqual(p?.task, "charge my laptop")
        XCTAssertEqual(PlacesReminders.parse("when i get to uni, print the lab sheet")?.place, "campus")
        XCTAssertNil(PlacesReminders.parse("buy milk"))
    }

    func testAddonCardFromJS() {
        let ctx = JSContextHelper.evaluate("({title: 'Water', progress: 1.5, items: ['a', 'b'], buttons: [{id: 'add', label: '+1'}]})")
        let card = AddonRuntime.card(from: ctx)
        XCTAssertEqual(card?.title, "Water")
        XCTAssertEqual(card?.progress, 1)
        XCTAssertEqual(card?.items, ["a", "b"])
        XCTAssertEqual(card?.buttons.first?.id, "add")
    }
}

import JavaScriptCore
enum JSContextHelper {
    static func evaluate(_ js: String) -> JSValue { JSContext()!.evaluateScript(js) }
}
