import XCTest
@testable import Ninth

final class ReminderPlannerTests: XCTestCase {
    private func kl(_ s: String) -> Date { NoteDate.parse(s)! }

    func testDeadlineLadderWithTime() {
        let now = kl("2026-12-01T10:00")
        let r = ReminderPlanner.plan(kind: .deadline, title: "DSA", due: kl("2026-12-11T17:00"), hasTime: true, now: now)
        XCTAssertEqual(r.map { NoteDate.format($0.fireAt, includeTime: true) },
                       ["2026-12-04T20:00", "2026-12-08T20:00", "2026-12-10T20:00", "2026-12-11T08:00", "2026-12-11T14:00"])
    }

    func testDeadlineLadderSkipsPast() {
        let now = kl("2026-12-10T21:00")
        let r = ReminderPlanner.plan(kind: .deadline, title: "DSA", due: kl("2026-12-11T17:00"), hasTime: true, now: now)
        XCTAssertEqual(r.map { NoteDate.format($0.fireAt, includeTime: true) }, ["2026-12-11T08:00", "2026-12-11T14:00"])
    }

    func testAllDayDeadlineIsEndOfDay() {
        let now = kl("2026-12-10T09:00")
        let r = ReminderPlanner.plan(kind: .deadline, title: "Essay", due: kl("2026-12-11"), hasTime: false, now: now)
        XCTAssertEqual(r.map { NoteDate.format($0.fireAt, includeTime: true) }, ["2026-12-10T20:00", "2026-12-11T08:00"])
    }

    func testQuietHours() {
        XCTAssertEqual(NoteDate.format(ReminderPlanner.respectQuietHours(kl("2026-12-11T03:00")), includeTime: true), "2026-12-11T07:30")
        XCTAssertEqual(NoteDate.format(ReminderPlanner.respectQuietHours(kl("2026-12-11T23:45")), includeTime: true), "2026-12-11T22:30")
        XCTAssertEqual(NoteDate.format(ReminderPlanner.respectQuietHours(kl("2026-12-11T12:00")), includeTime: true), "2026-12-11T12:00")
    }

    func testEventAndTask() {
        let now = kl("2026-12-10T09:00")
        XCTAssertEqual(ReminderPlanner.plan(kind: .event, title: "Dinner", due: kl("2026-12-10T20:00"), hasTime: true, now: now)
            .map { NoteDate.format($0.fireAt, includeTime: true) }, ["2026-12-10T19:30"])
        XCTAssertEqual(ReminderPlanner.plan(kind: .task, title: "Call mum", due: kl("2026-12-11"), hasTime: false, now: now)
            .map { NoteDate.format($0.fireAt, includeTime: true) }, ["2026-12-11T09:00"])
        XCTAssertTrue(ReminderPlanner.plan(kind: .task, title: "Past", due: kl("2026-12-09T10:00"), hasTime: true, now: now).isEmpty)
    }
}

final class CreatureRulesTests: XCTestCase {
    let catalog = CreatureCatalog.load(bundle: Bundle(for: AppContainer.self))

    func testCatalogLoadsAllLines() {
        XCTAssertEqual(catalog.lines.map(\.id), ["mind", "body", "spark"])
        XCTAssertTrue(catalog.lines.allSatisfy { $0.stages.count == 4 })
        XCTAssertEqual(catalog.stageXP.count, 4)
        XCTAssertEqual(Set(catalog.lines.flatMap { $0.stages.map(\.sprite) }).count, 12)
    }

    func testEverySpriteIsInTheAssetCatalog() {
        for stage in catalog.lines.flatMap(\.stages) {
            let image = UIImage(named: stage.sprite, in: Bundle(for: AppContainer.self), with: nil)
            XCTAssertNotNil(image, "missing sprite \(stage.sprite)")
            if let image {
                XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), 64, "\(stage.sprite) bigger than the 64 px reference")
            }
        }
    }

    func testStageThresholds() {
        let t = [0, 600, 2500, 8000]
        XCTAssertEqual(CreatureRules.stage(forTotalXP: 0, thresholds: t, stageCount: 4), 1)
        XCTAssertEqual(CreatureRules.stage(forTotalXP: 599, thresholds: t, stageCount: 4), 1)
        XCTAssertEqual(CreatureRules.stage(forTotalXP: 600, thresholds: t, stageCount: 4), 2)
        XCTAssertEqual(CreatureRules.stage(forTotalXP: 9999, thresholds: t, stageCount: 4), 4)
        XCTAssertEqual(CreatureRules.stage(forTotalXP: 9999, thresholds: t, stageCount: 2), 2)
    }

    func testEvolutionHappensOnceAndIsPermanent() {
        var s = CreatureState(lineID: "mind")
        var evo: CreatureState.Evolution?
        (s, evo) = CreatureRules.apply([.mind: 599], to: s, catalog: catalog)
        XCTAssertNil(evo)
        (s, evo) = CreatureRules.apply([.bond: 1], to: s, catalog: catalog)
        XCTAssertEqual(evo?.from, "Wickling")
        XCTAssertEqual(evo?.to, "Lumoth")
        XCTAssertEqual(s.stage, 2)
        (s, evo) = CreatureRules.apply([.mind: -500], to: s, catalog: catalog)
        XCTAssertNil(evo)
        XCTAssertEqual(s.xp(.mind), 599, "XP never goes down")
        XCTAssertEqual(s.stage, 2)
        XCTAssertEqual(s.evolutionLog.count, 1)
    }

    func testXPForCaptures() {
        XCTAssertEqual(CreatureRules.xp(for: .workout)[.body], 10)
        XCTAssertEqual(CreatureRules.xp(for: .songIdea)[.spark], 8)
        XCTAssertTrue(CaptureKind.allCases.allSatisfy { (CreatureRules.xp(for: $0)[.bond] ?? 0) > 0 })
    }

    func testEarlyBonus() {
        let now = Date()
        XCTAssertEqual(CreatureRules.xpForCompleting(kind: .deadline, due: now.addingTimeInterval(3 * 86_400), now: now)[.mind], 30)
        XCTAssertEqual(CreatureRules.xpForCompleting(kind: .deadline, due: now.addingTimeInterval(-3600), now: now)[.mind], 20)
    }

    func testProgress() {
        var s = CreatureState(lineID: "body")
        s.xp[.body] = 300
        XCTAssertEqual(CreatureRules.progressToNextStage(s, catalog: catalog)!, 0.5, accuracy: 0.001)
        s.stage = 4
        XCTAssertNil(CreatureRules.progressToNextStage(s, catalog: catalog))
    }

    func testMoodNeverSad() {
        let kl = { (s: String) in NoteDate.parse(s)! }
        XCTAssertEqual(CreatureMood.current(now: kl("2026-12-10T03:00"), lastCapture: nil, hasDeadlineSoon: false), .sleepy)
        XCTAssertEqual(CreatureMood.current(now: kl("2026-12-10T12:00"), lastCapture: kl("2026-12-01T12:00"), hasDeadlineSoon: false), .lazy)
        XCTAssertEqual(CreatureMood.current(now: kl("2026-12-10T12:00"), lastCapture: kl("2026-12-10T11:59"), hasDeadlineSoon: false), .hyped)
    }
}

final class NoteWriterTests: XCTestCase {
    private let now = NoteDate.parse("2026-12-14T09:30")!

    func testDeadlineNote() {
        let draft = CaptureDraft(text: "DSA assignment due Friday 5pm", kind: .deadline, title: "DSA assignment",
                                 due: NoteDate.parse("2026-12-18T17:00"), dueHasTime: true, subject: "DSA",
                                 amount: nil, people: [], confidence: 0.9)
        guard case .newNote(let folder, let title, let note) = NoteWriter.output(for: draft, id: "n-x", now: now) else {
            return XCTFail("expected a new note")
        }
        XCTAssertEqual(folder, "Uni/Deadlines")
        XCTAssertEqual(title, "DSA assignment")
        XCTAssertEqual(note["ninth_id"], "n-x")
        XCTAssertEqual(note["type"], "deadline")
        XCTAssertEqual(note["due"], "2026-12-18T17:00")
        XCTAssertEqual(note["status"], "open")
        XCTAssertEqual(note["subject"], "DSA")
        XCTAssertTrue(note.body.hasPrefix("# DSA assignment\n"))
        // And the index reads it back.
        let item = ItemIndex.item(from: MarkdownNote(parsing: note.serialized()), path: "Uni/Deadlines/DSA assignment.md")
        XCTAssertEqual(item?.kind, .deadline)
        XCTAssertEqual(item?.title, "DSA assignment")
        XCTAssertEqual(item?.dueHasTime, true)
        XCTAssertEqual(item?.isOpen, true)
    }

    func testPeopleBecomeWikilinks() {
        let draft = CaptureDraft(text: "dinner with Aisyah", kind: .event, title: "Dinner with Aisyah", due: nil, dueHasTime: false,
                                 subject: nil, amount: nil, people: ["Aisyah"], confidence: 0.6)
        guard case .newNote(_, _, let note) = NoteWriter.output(for: draft, id: "n-y", now: now) else { return XCTFail() }
        XCTAssertEqual(note.list("people"), ["[[Aisyah]]"])
    }

    func testExpenseAppendsToMonthlyLog() {
        let draft = CaptureDraft(text: "spent RM12 on nasi lemak", kind: .expense, title: "Spent RM12 on nasi lemak", due: nil,
                                 dueHasTime: false, subject: nil, amount: 12, people: [], confidence: 0.9)
        guard case .append(let path, let text, _) = NoteWriter.output(for: draft, id: "n-z", now: now) else { return XCTFail() }
        XCTAssertEqual(path, "Money/2026-12.md")
        XCTAssertTrue(text.hasPrefix("- 2026-12-14 09:30 · RM12 · "))
    }

    func testJournalAppendsToDailyNote() {
        let draft = CaptureDraft(text: "feeling good", kind: .journal, title: "Feeling good", due: nil, dueHasTime: false,
                                 subject: nil, amount: nil, people: [], confidence: 0.8)
        guard case .append(let path, let text, let header) = NoteWriter.output(for: draft, id: "n-j", now: now) else { return XCTFail() }
        XCTAssertEqual(path, "Journal/2026-12-14.md")
        XCTAssertEqual(text, "\n## 09:30\nfeeling good\n")
        XCTAssertTrue(header.contains("type: journal"))
    }

    func testInboxParsingAndLine() {
        let text = "# Inbox\n\n- [ ] one\n- [x] done\n  - [ ] nested\nnot a task\n"
        XCTAssertEqual(ItemIndex.parseInbox(text).map(\.text), ["one", "nested"])
        XCTAssertEqual(ItemIndex.parseInbox(text).map(\.lineNumber), [2, 4])
        let draft = CaptureDraft(text: "hmm", kind: .note, title: "Hmm", due: nil, dueHasTime: false, subject: nil, amount: nil, people: [], confidence: 0.1)
        let line = NoteWriter.inboxLine(for: draft, filedAt: "Notes/Hmm.md", now: now)
        XCTAssertEqual(line, "- [ ] hmm _(2026-12-14 09:30, guessed note)_ → [[Notes/Hmm]]\n")
        XCTAssertEqual(InboxView.plainText(String(line.dropFirst(6).dropLast())), "hmm")
    }
}

final class BriefingTests: XCTestCase {
    func testComposeMentionsFirstEventAndDue() {
        let day = NoteDate.parse("2026-12-15")!   // Tuesday
        let input = Briefing.Input(
            day: day,
            events: [(title: "DSA lecture", start: NoteDate.parse("2026-12-15T10:00")!, location: "CQAR1001"),
                     (title: "Lab", start: NoteDate.parse("2026-12-15T14:00")!, location: nil),
                     (title: "Tomorrow thing", start: NoteDate.parse("2026-12-16T10:00")!, location: nil)],
            due: [(title: "DSA assignment", due: NoteDate.parse("2026-12-17T17:00")!, kind: .deadline)],
            creatureName: "Wickling"
        )
        let (title, body) = Briefing.compose(input)
        XCTAssertEqual(title, "Morning, Nines ☀️")
        XCTAssertTrue(body.contains("2 things today, first is DSA lecture at 10:00"), body)
        XCTAssertTrue(body.contains("(CQAR1001)"), body)
        XCTAssertTrue(body.contains("Due soon: DSA assignment"), body)
        XCTAssertTrue(body.contains("Tiny mission"), body)
    }

    func testNextBriefingDay() {
        let early = NoteDate.parse("2026-12-15T06:00")!
        let late = NoteDate.parse("2026-12-15T09:00")!
        XCTAssertEqual(NoteDate.format(Briefing.nextBriefingDay(now: early), includeTime: false), "2026-12-15")
        XCTAssertEqual(NoteDate.format(Briefing.nextBriefingDay(now: late), includeTime: false), "2026-12-16")
    }
}
