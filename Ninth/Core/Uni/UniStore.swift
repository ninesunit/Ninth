import Foundation
import Observation
import GRDB
import EventKit
import Vision
import UIKit

/// Uni: chapters (trimesters), subjects, timetable from the iPhone Calendar, attendance
/// guard, grades, exam bosses, flashcards, screenshot import, chapter close (CLAUDE.md §7.4).
@MainActor
@Observable
final class UniStore {
    private(set) var chapters: [Chapter] = []
    private(set) var subjects: [Subject] = []
    private(set) var attendance: [String: [AttendanceRecord]] = [:]
    private(set) var assessments: [String: [Assessment]] = [:]
    private(set) var dueCards = 0

    private let db: AppDatabase
    private let calendar: CalendarService
    private let vault: VaultStore
    private let index: ItemIndex
    private let creature: CreatureStore
    private let models: ModelManager

    init(db: AppDatabase, calendar: CalendarService, vault: VaultStore, index: ItemIndex, creature: CreatureStore, models: ModelManager) {
        self.db = db
        self.calendar = calendar
        self.vault = vault
        self.index = index
        self.creature = creature
        self.models = models
    }

    var currentChapter: Chapter? {
        let now = Date()
        return chapters.first { !$0.closed && $0.start <= now && now <= $0.end } ?? chapters.first { !$0.closed }
    }

    var activeSubjects: [Subject] { subjects.filter { !$0.archived } }

    // MARK: Loading

    func reload() async {
        do {
            let (c, s, a, g, cards) = try await db.reader.read { db in
                (try Chapter.order(Column("start").desc).fetchAll(db),
                 try Subject.order(Column("code")).fetchAll(db),
                 try AttendanceRecord.order(Column("start")).fetchAll(db),
                 try Assessment.order(Column("id")).fetchAll(db),
                 try Flashcard.filter(Column("due") <= Date()).fetchCount(db))
            }
            chapters = c
            subjects = s
            attendance = Dictionary(grouping: a, by: \.subjectCode)
            assessments = Dictionary(grouping: g, by: \.subjectCode)
            dueCards = cards
        } catch {
            Log.error("Uni reload failed: \(error)", category: "uni")
        }
    }

    // MARK: Chapters

    func createChapter(name: String, start: Date, end: Date) async {
        let chapter = Chapter(name: name, start: start, end: end)
        do {
            try await db.writer.write { db in var x = chapter; try x.insert(db) }
            var note = MarkdownNote()
            note["type"] = "chapter"
            note["start"] = NoteDate.format(start, includeTime: false)
            note["end"] = NoteDate.format(end, includeTime: false)
            note.body = "# \(name)\n\nA new chapter. Let's make it a good one.\n"
            let folder = "Uni/\(FileNames.sanitize(name))"
            if !(await vault.io.exists("\(folder)/Chapter.md")) {
                try await vault.io.writeText(note.serialized(), to: "\(folder)/Chapter.md")
            }
            Log.notice("Chapter created: \(name)", category: "uni")
        } catch {
            Log.error("Create chapter failed: \(error)", category: "uni")
        }
        await reload()
    }

    /// Closes the chapter: archives subjects, writes a summary to Uni/Archive/<name>/,
    /// awards a big XP bonus (evolution check happens in CreatureStore).
    func closeChapter(_ chapter: Chapter) async -> String {
        guard let id = chapter.id else { return "" }
        let subs = subjects.filter { $0.chapterID == id || $0.chapterID == nil }
        var lines = ["# \(chapter.name) — chapter closed", "", "| Subject | Attendance | Grade so far |", "|---|---|---|"]
        for s in subs {
            let att = attendanceSummary(for: s)
            let g = gradeSummary(for: s)
            lines.append("| \(s.code) \(s.name) | \(Int(att.rate * 100))% | \(g.projectedGrade ?? "—") \(g.currentAverage.map { String(format: "(%.0f%%)", $0) } ?? "") |")
        }
        lines.append("")
        lines.append("Closed \(NoteDate.format(Date(), includeTime: false)). On to the next one.")
        let text = lines.joined(separator: "\n") + "\n"
        do {
            try await vault.io.writeText(text, to: "Uni/Archive/\(FileNames.sanitize(chapter.name))/Summary.md")
            try await db.writer.write { db in
                var c = chapter
                c.closed = true
                try c.update(db)
                for var s in subs { s.archived = true; try s.update(db) }
            }
            creature.award([.mind: 300, .bond: 50], reason: "chapter close \(chapter.name)")
        } catch {
            Log.error("Close chapter failed: \(error)", category: "uni")
        }
        await reload()
        return text
    }

    // MARK: Subjects

    /// Subject codes found in calendar events (last 60 days + next 60), not yet added.
    func suggestedSubjects() -> [(code: String, name: String, matches: Int)] {
        guard CalendarService.hasReadAccess else { return [] }
        let store = EKEventStore()
        let pred = store.predicateForEvents(withStart: Date().addingTimeInterval(-60 * 86_400), end: Date().addingTimeInterval(60 * 86_400), calendars: nil)
        var found: [String: (String, Int)] = [:]
        for e in store.events(matching: pred) {
            guard let title = e.title, let code = UniMath.subjectCode(in: title) else { continue }
            let name = UniMath.subjectName(from: title, code: code)
            if let prev = found[code] {
                found[code] = (prev.0.count <= name.count ? prev.0 : name, prev.1 + 1)
            } else {
                found[code] = (name, 1)
            }
        }
        let existing = Set(subjects.map(\.code))
        return found.filter { !existing.contains($0.key) }
            .map { (code: $0.key, name: $0.value.0, matches: $0.value.1) }
            .sorted { $0.code < $1.code }
    }

    /// Zero-input setup: every subject code that appears on 2+ calendar events becomes a subject.
    func autoAddSubjectsFromCalendar() async {
        guard UserDefaults.standard.object(forKey: "uni.autoSubjects") as? Bool ?? true else { return }
        for s in suggestedSubjects() where s.matches >= 2 {
            await addSubject(code: s.code, name: s.name)
            Log.info("Auto-added subject \(s.code) from calendar", category: "uni")
        }
    }

    func addSubject(code: String, name: String, minAttendance: Double = 0.8) async {
        let subject = Subject(code: code.uppercased(), name: name, chapterID: currentChapter?.id, matchText: code.uppercased(), minAttendance: minAttendance)
        do {
            try await db.writer.write { db in try subject.save(db) }
            let folder = "Uni/\(FileNames.sanitize(currentChapter?.name ?? "Subjects"))/\(subject.code)"
            if !(await vault.io.exists("\(folder)/\(subject.code).md")) {
                var note = MarkdownNote()
                note["type"] = "subject"
                note["code"] = subject.code
                note["name"] = name
                note.body = "# \(subject.code) \(name)\n\nLecturer:\nRooms:\n\nDrop slides/PDFs into `Materials/` and Ninth will index them.\n"
                try await vault.io.writeText(note.serialized(), to: "\(folder)/\(subject.code).md")
            }
        } catch {
            Log.error("Add subject failed: \(error)", category: "uni")
        }
        await reload()
    }

    func updateSubject(_ s: Subject) async {
        _ = try? await db.writer.write { db in try s.update(db) }
        await reload()
    }

    func deleteSubject(_ s: Subject) async {
        _ = try? await db.writer.write { db in try s.delete(db) }
        await reload()
    }

    func subject(matching title: String) -> Subject? {
        activeSubjects.first { s in
            let key = (s.matchText?.isEmpty == false ? s.matchText! : s.code)
            return title.localizedCaseInsensitiveContains(key)
        }
    }

    // MARK: Timetable + attendance

    /// This week's classes (Mon-Sun, Malaysia time) for active subjects.
    func week(containing day: Date = Date()) -> [(day: Date, classes: [CalendarService.Upcoming])] {
        let cal = ReminderPlanner.calendar
        guard CalendarService.hasReadAccess,
              let interval = cal.dateInterval(of: .weekOfYear, for: day) else { return [] }
        let store = EKEventStore()
        let events = store.events(matching: store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil))
        let classes = events.compactMap { e -> CalendarService.Upcoming? in
            guard let title = e.title, !e.isAllDay, subject(matching: title) != nil else { return nil }
            return .init(id: e.calendarItemIdentifier + "@\(Int(e.startDate.timeIntervalSince1970))", title: title, start: e.startDate, end: e.endDate,
                         location: e.location, calendarName: e.calendar.title, isAllDay: false)
        }
        return (0..<7).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: interval.start) else { return nil }
            return (day: d, classes: classes.filter { cal.isDate($0.start, inSameDayAs: d) }.sorted { $0.start < $1.start })
        }
    }

    /// Records finished classes as attended (Ninth notices, Nines doesn't tick — he only
    /// marks the ones he missed). Awards a little Mind XP per class.
    func syncAttendance() async {
        guard CalendarService.hasReadAccess, !activeSubjects.isEmpty else { return }
        let start = currentChapter?.start ?? Date().addingTimeInterval(-30 * 86_400)
        let store = EKEventStore()
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: Date(), calendars: nil))
        var newRecords: [AttendanceRecord] = []
        for e in events where !e.isAllDay && e.endDate < Date() {
            guard let title = e.title, let s = subject(matching: title) else { continue }
            let key = e.calendarItemIdentifier + "@\(Int(e.startDate.timeIntervalSince1970))"
            newRecords.append(AttendanceRecord(eventKey: key, subjectCode: s.code, title: title, start: e.startDate, attended: true))
        }
        let records = newRecords
        let inserted: Int = (try? await db.writer.write { db in
            var n = 0
            for r in records where try !AttendanceRecord.exists(db, key: r.eventKey) {
                try r.insert(db)
                n += 1
            }
            return n
        }) ?? 0
        if inserted > 0 {
            creature.award([.mind: 3 * inserted], reason: "\(inserted) class(es) attended")
            Log.info("Attendance: \(inserted) new class(es)", category: "uni")
        }
        await reload()
    }

    func setAttended(_ record: AttendanceRecord, _ attended: Bool) async {
        var changed = record
        changed.attended = attended
        changed.confirmed = true
        let r = changed
        _ = try? await db.writer.write { db in try r.update(db) }
        await reload()
    }

    func attendanceSummary(for s: Subject) -> UniMath.AttendanceSummary {
        let records = attendance[s.code] ?? []
        return UniMath.attendance(attended: records.filter(\.attended).count, held: records.count,
                                  remaining: remainingClasses(for: s), minimum: s.minAttendance)
    }

    /// Classes left this chapter, from the calendar.
    func remainingClasses(for s: Subject) -> Int {
        guard CalendarService.hasReadAccess, let end = currentChapter?.end, end > Date() else { return 0 }
        let store = EKEventStore()
        return store.events(matching: store.predicateForEvents(withStart: Date(), end: end, calendars: nil))
            .filter { !$0.isAllDay && ($0.title.map { subject(matching: $0)?.code == s.code } ?? false) }
            .count
    }

    // MARK: Grades

    func gradeSummary(for s: Subject) -> UniMath.GradeSummary {
        UniMath.summary((assessments[s.code] ?? []).map { (weight: $0.weight, score: $0.score, max: $0.maxScore) })
    }

    func saveAssessment(_ a: Assessment) async {
        _ = try? await db.writer.write { db in var x = a; try x.save(db) }
        await reload()
    }

    func deleteAssessment(_ a: Assessment) async {
        _ = try? await db.writer.write { db in try a.delete(db) }
        await reload()
    }

    // MARK: Exam bosses

    struct Boss: Identifiable, Hashable {
        var item: VaultItem
        var hp: Int
        var id: String { item.id }
    }

    func bosses() async -> [Boss] {
        let exams = index.openItems.filter { $0.kind == .deadline && UniMath.isExam($0.title) }
        var out: [Boss] = []
        for exam in exams {
            let subject = exam.subject
            let since = Date().addingTimeInterval(-45 * 86_400)
            let (captures, minutes): (Int, Double) = (try? await db.reader.read { db in
                let caps = try NoteRecord
                    .filter(Column("subject") == subject && Column("type") != "deadline" && Column("created") >= since)
                    .fetchCount(db)
                let mins = try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(minutes),0) FROM focusSession WHERE subjectCode = ? AND start >= ?", arguments: [subject, since]) ?? 0
                return (caps, mins)
            }) ?? (0, 0)
            out.append(Boss(item: exam, hp: UniMath.bossHP(prepCaptures: captures, focusMinutes: minutes)))
        }
        return out.sorted { ($0.item.due ?? .distantFuture) < ($1.item.due ?? .distantFuture) }
    }

    // MARK: Flashcards

    func cardsDue(subject: String?) async -> [Flashcard] {
        (try? await db.reader.read { db in
            var q = Flashcard.filter(Column("due") <= Date())
            if let subject { q = q.filter(Column("subjectCode") == subject) }
            return try q.order(Column("due")).limit(30).fetchAll(db)
        }) ?? []
    }

    func grade(_ card: Flashcard, quality: Int) async {
        let r = UniMath.review(interval: card.interval, ease: card.ease, reps: card.reps, quality: quality, now: Date())
        var updated = card
        updated.interval = r.interval; updated.ease = r.ease; updated.reps = r.reps; updated.due = r.due
        let c = updated
        _ = try? await db.writer.write { db in try c.update(db) }
        if quality > 0 { creature.award([.mind: 1], reason: "flashcard") }
        await reload()
    }

    /// Makes flashcards from a subject's notes: the local model when it's downloaded,
    /// otherwise "term: definition" / "X is Y" lines from the notes.
    func generateCards(for subject: Subject) async -> Int {
        let notes: [NoteRecord] = (try? await db.reader.read { db in
            try NoteRecord.filter(Column("subject") == subject.code || Column("folder").like("%\(subject.code)%"))
                .order(Column("modified").desc).limit(8).fetchAll(db)
        }) ?? []
        guard !notes.isEmpty else { return 0 }
        var pairs: [(String, String)] = []
        if models.hasModel {
            let system = await PromptLibrary.load("flashcards", vault: vault.io)
            let text = notes.map { "\($0.title): \($0.body.prefix(600))" }.joined(separator: "\n\n")
            if let json = await models.complete([ChatMessage(role: .system, content: system), ChatMessage(role: .user, content: text)],
                                                maxTokens: 500, temperature: 0.3, grammar: Grammars.flashcards) {
                pairs = Grammars.parseFlashcards(json)
            }
        }
        if pairs.isEmpty {
            pairs = notes.flatMap { UniStore.heuristicCards(from: $0.body) }
        }
        let now = Date()
        let cards = pairs.prefix(20).map { Flashcard(subjectCode: subject.code, notePath: nil, front: $0.0, back: $0.1, due: now) }
        _ = try? await db.writer.write { db in
            for var c in cards { try c.insert(db) }
        }
        await reload()
        Log.info("Made \(cards.count) flashcards for \(subject.code)", category: "uni")
        return cards.count
    }

    nonisolated static func heuristicCards(from text: String) -> [(String, String)] {
        text.components(separatedBy: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: CharacterSet(charactersIn: " -•*\t"))
            if let r = line.range(of: ": "), line.distance(from: line.startIndex, to: r.lowerBound) < 50 {
                let term = String(line[..<r.lowerBound]), def = String(line[r.upperBound...])
                guard term.count >= 2, def.count >= 6 else { return nil }
                return ("What is \(term)?", def)
            }
            if let r = line.range(of: " is ", options: .caseInsensitive), line.distance(from: line.startIndex, to: r.lowerBound) < 40, line.count < 200 {
                let term = String(line[..<r.lowerBound])
                return ("What is \(term)?", String(line[r.upperBound...]))
            }
            return nil
        }
    }

    // MARK: Screenshot import (OCR)

    /// Reads a timetable / announcement screenshot and proposes captures, one per line that
    /// looks like a deadline, task or event.
    nonisolated static func recognizeLines(in image: UIImage) async -> [String] {
        guard let cg = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do { try VNImageRequestHandler(cgImage: cg).perform([request]) } catch { return [] }
        return (request.results ?? [])
            .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
            .compactMap { $0.topCandidates(1).first?.string }
    }

    /// Groups OCR lines into candidate sentences and keeps those the router files as
    /// deadline/task/event with a date.
    func proposals(fromOCR lines: [String], router: CaptureRouter) -> [CaptureDraft] {
        var merged: [String] = []
        for line in lines {
            if let last = merged.last, last.count < 60, !line.isEmpty, line.first?.isLowercase == true {
                merged[merged.count - 1] = last + " " + line
            } else {
                merged.append(line)
            }
        }
        return merged.map { router.route($0) }.filter { [.deadline, .task, .event].contains($0.kind) && $0.due != nil }
    }
}
