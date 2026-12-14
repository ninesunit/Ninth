import Foundation
import GRDB
import UserNotifications

/// Pure parsing of uni documents (teaching plans, course outlines, assignment briefs).
/// Tested in CI with real-looking text.
enum TeachingPlanParser {
    struct FoundAssessment: Equatable, Sendable {
        var name: String
        var weight: Double
        var isFinal: Bool
        var due: Date?
        var dueWeek: Int?
    }

    static let assessmentWords = ["assignment", "quiz", "test", "exam", "examination", "project", "lab", "presentation",
                                  "report", "midterm", "mid-term", "final", "tutorial", "participation", "coursework", "case study", "practical"]

    static func codes(in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "\\b[A-Z]{3}\\d{4}\\b") else { return [] }
        var seen: [String] = []
        for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            if let r = Range(m.range, in: text), !seen.contains(String(text[r])) { seen.append(String(text[r])) }
        }
        return seen
    }

    /// "TDS3651 DATA STRUCTURES AND ALGORITHMS" → "Data Structures and Algorithms".
    static func name(for code: String, in text: String) -> String? {
        let lines = text.components(separatedBy: .newlines)
        for (i, raw) in lines.enumerated() where raw.contains(code) {
            // The name is usually on the same line, or the next one ("Subject Name: …").
            for candidate in [raw] + lines.dropFirst(i + 1).prefix(2) {
                if let name = cleanName(candidate, code: code) { return name }
            }
        }
        return nil
    }

    private static func cleanName(_ raw: String, code: String) -> String? {
        var line = raw.replacingOccurrences(of: code, with: " ")
        for noise in ["Subject Code", "Subject Name", "Course Code", "Course Name", "Subject", "Course", "Code", "Name", ":", "-", "–", "|", "(", ")"] {
            line = line.replacingOccurrences(of: noise, with: " ")
        }
        line = line.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let lower = line.lowercased()
        guard line.filter(\.isLetter).count >= 6, line.count <= 70, !lower.contains("lecture"), !lower.contains("tutorial"),
              !lower.contains("teaching plan"), !lower.contains("university"), codes(in: line).isEmpty else { return nil }
        return titleCase(line)
    }

    static func titleCase(_ s: String) -> String {
        let small: Set<String> = ["and", "of", "the", "for", "in", "to", "a", "an", "with"]
        return s.lowercased().split(separator: " ").enumerated().map { i, w in
            let word = String(w)
            if i > 0 && small.contains(word) { return word }
            if word.count <= 3 && word.uppercased() == word.uppercased() && ["ai", "ui", "ux", "it", "os"].contains(word) { return word.uppercased() }
            return word.prefix(1).uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }

    /// Assessment lines: a known word + a percentage on the same line.
    static func assessments(in text: String, chapterStart: Date?) -> [FoundAssessment] {
        guard let re = try? NSRegularExpression(pattern: "(\\d{1,3}(?:\\.\\d+)?)\\s?%") else { return [] }
        var out: [FoundAssessment] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            guard assessmentWords.contains(where: lower.contains),
                  let m = re.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let wr = Range(m.range(at: 1), in: line), let weight = Double(line[wr]), weight > 0, weight <= 100 else { continue }
            var name = String(line[..<wr.lowerBound])
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: " :-–|\t•*")).replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
            guard name.count >= 3, name.count <= 60, !out.contains(where: { $0.name.lowercased() == name.lowercased() }) else { continue }
            let tail = String(line[wr.upperBound...])
            let week = Self.week(in: tail) ?? Self.week(in: name)
            var due = Self.date(in: tail)
            if due == nil, let week, let start = chapterStart {
                due = ReminderPlanner.calendar.date(byAdding: .day, value: (week - 1) * 7 + 4, to: start)  // Friday of that week
            }
            let isFinal = lower.contains("final") || (lower.contains("exam") && !lower.contains("mid"))
            out.append(FoundAssessment(name: name, weight: weight, isFinal: isFinal, due: isFinal ? nil : due, dueWeek: week))
        }
        // Weights over 100% usually means a table repeated the totals; keep the first 100%.
        var total = 0.0
        return out.filter { total += $0.weight; return total <= 100.5 }
    }

    static func week(in s: String) -> Int? {
        guard let r = s.range(of: "(?i)week\\s*(\\d{1,2})", options: .regularExpression) else { return nil }
        return Int(s[r].filter(\.isNumber))
    }

    static func date(in s: String) -> Date? {
        guard let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let m = d.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return m.date
    }

    /// "Week 3: Stacks and Queues" → (3, "Stacks and Queues").
    static func weeklyTopics(in text: String) -> [(week: Int, topic: String)] {
        guard let re = try? NSRegularExpression(pattern: "(?im)^\\s*week\\s*(\\d{1,2})\\s*[:.\\-–)]?\\s*(.{3,80})$") else { return [] }
        var out: [(week: Int, topic: String)] = []
        for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let wr = Range(m.range(at: 1), in: text), let tr = Range(m.range(at: 2), in: text), let w = Int(text[wr]) else { continue }
            let topic = text[tr].trimmingCharacters(in: .whitespaces)
            if !out.contains(where: { $0.week == w }), topic.filter(\.isLetter).count >= 3 { out.append((w, topic)) }
        }
        return out.sorted { $0.week < $1.week }
    }

    enum Kind: String, Sendable { case teachingPlan = "teaching_plan", timetable, brief, material }

    static func classify(path: String, text: String) -> Kind {
        let l = (path + " " + text.prefix(1500)).lowercased()
        if ["teaching plan", "lesson plan", "course outline", "subject outline", "course plan", "assessment breakdown", "teaching schedule"].contains(where: l.contains) { return .teachingPlan }
        if l.contains("timetable") || l.contains("time table") { return .timetable }
        if (l.contains("assignment") || l.contains("project")) && (l.contains("due") || l.contains("submission") || l.contains("deadline")) { return .brief }
        return .material
    }

    /// "Trimester 2610", "T2610", "2025/26 T1" … else the folder name itself.
    static func chapterName(fromFolder name: String) -> String {
        name.trimmingCharacters(in: .whitespaces)
    }
}

/// Detects replaced / cancelled / moved classes between two calendar snapshots.
enum ClassChangeDetector {
    struct Snapshot: Codable, Hashable, Sendable { var key: String; var title: String; var start: Date; var location: String? }

    enum Change: Equatable, Sendable {
        case cancelled(Snapshot)
        case moved(from: Snapshot, to: Snapshot)
        case added(Snapshot, replacement: Bool)

        var message: String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_MY")
            f.timeZone = NoteDate.timeZone
            f.dateFormat = "EEE d MMM, h:mm a"
            switch self {
            case .cancelled(let s): return "Cancelled: \(s.title) on \(f.string(from: s.start))."
            case .moved(let a, let b):
                let room = b.location != a.location ? " in \(b.location ?? "?")" : ""
                return "Moved: \(b.title) → \(f.string(from: b.start))\(room)."
            case .added(let s, let replacement):
                return "\(replacement ? "Replacement class" : "New class"): \(s.title) on \(f.string(from: s.start))\(s.location.map { " in \($0)" } ?? "")."
            }
        }
    }

    /// `old` and `new` cover the same future window. Events that simply passed aren't changes.
    static func diff(old: [Snapshot], new: [Snapshot], now: Date) -> [Change] {
        let oldFuture = old.filter { $0.start > now }
        let newByKey = Dictionary(new.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let oldByKey = Dictionary(oldFuture.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var changes: [Change] = []
        for o in oldFuture {
            if let n = newByKey[o.key] {
                if isCancelledTitle(n.title) && !isCancelledTitle(o.title) { changes.append(.cancelled(o)) }
                else if abs(n.start.timeIntervalSince(o.start)) > 60 || n.location != o.location { changes.append(.moved(from: o, to: n)) }
            } else {
                changes.append(.cancelled(o))
            }
        }
        for n in new where oldByKey[n.key] == nil && n.start > now && !isCancelledTitle(n.title) {
            let l = n.title.lowercased()
            let replacement = ["replacement", "replace", "make-up", "makeup", "make up", "ganti"].contains(where: l.contains)
            changes.append(.added(n, replacement: replacement))
        }
        return changes
    }

    static func isCancelledTitle(_ t: String) -> Bool {
        let l = t.lowercased()
        return l.contains("cancel") || l.contains("batal") || l.contains("no class")
    }
}

/// Watches the trimester folder Nines picked once, and imports everything automatically.
@MainActor
final class UniImporter {
    struct Report: Equatable { var files = 0; var subjects = 0; var assessments = 0; var deadlines = 0; var indexed = 0; var chapter: String? }

    private let db: AppDatabase
    private let uni: UniStore
    private let capture: CaptureService
    private static let bookmarkKey = "uni.folderBookmark"
    private static let doneKey = "uni.importedFiles"   // path → mtime

    init(db: AppDatabase, uni: UniStore, capture: CaptureService) {
        self.db = db
        self.uni = uni
        self.capture = capture
    }

    var folderName: String? { resolveFolder()?.lastPathComponent }

    func setFolder(_ url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
            UserDefaults.standard.removeObject(forKey: Self.doneKey)
            return nil
        } catch {
            return "Couldn't remember that folder: \(error.localizedDescription)"
        }
    }

    private func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    /// Scans new/changed files. Subfolders that look like separate trimesters become chapters.
    func run() async -> Report? {
        guard let root = resolveFolder() else { return nil }
        let scoped = root.startAccessingSecurityScopedResource()
        defer { if scoped { root.stopAccessingSecurityScopedResource() } }
        var done = UserDefaults.standard.dictionary(forKey: Self.doneKey) as? [String: Double] ?? [:]
        var report = Report()

        try? FileManager.default.startDownloadingUbiquitousItem(at: root)
        let files = Self.listFiles(root)
        // Chapter: the current one, else one named after the folder with dates from the calendar.
        if uni.currentChapter == nil {
            let start = Self.guessChapterStart(now: Date())
            await uni.createChapter(name: TeachingPlanParser.chapterName(fromFolder: root.lastPathComponent), start: start,
                                    end: start.addingTimeInterval(14 * 7 * 86_400))
            report.chapter = root.lastPathComponent
        }
        let chapterStart = uni.currentChapter?.start

        for file in files {
            let rel = String(file.path.dropFirst(root.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let mtime = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
            if let d = done[rel], abs(d - mtime) < 1 { continue }
            guard let text = await DocumentText.extract(from: file), text.count > 20 else { done[rel] = mtime; continue }
            report.files += 1

            // Subject: code in the path (folder per subject) or in the text.
            let pathCodes = TeachingPlanParser.codes(in: rel.uppercased())
            let textCodes = TeachingPlanParser.codes(in: text)
            let code = pathCodes.first ?? textCodes.first
            if let code, !uni.subjects.contains(where: { $0.code == code }) {
                let folderName = rel.components(separatedBy: "/").first { $0.uppercased().contains(code) }
                let name = TeachingPlanParser.name(for: code, in: text)
                    ?? folderName.map { TeachingPlanParser.titleCase($0.replacingOccurrences(of: code, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " -_"))) }
                    ?? code
                await uni.addSubject(code: code, name: name.isEmpty ? code : name)
                report.subjects += 1
            }

            let kind = TeachingPlanParser.classify(path: rel, text: text)
            if let code, kind == .teachingPlan || kind == .brief {
                let found = TeachingPlanParser.assessments(in: text, chapterStart: chapterStart)
                let existing = Set((uni.assessments[code] ?? []).map { $0.name.lowercased() })
                for a in found where !existing.contains(a.name.lowercased()) {
                    await uni.saveAssessment(Assessment(subjectCode: code, name: a.name, weight: a.weight, isFinal: a.isFinal))
                    report.assessments += 1
                    if let due = a.due, due > Date() {
                        let draft = CaptureDraft(text: "\(code) \(a.name) (\(Int(a.weight))%)", kind: .deadline, title: "\(code) \(a.name)",
                                                 due: due, dueHasTime: false, subject: code, amount: nil, people: [], confidence: 1)
                        await capture.save(draft)
                        report.deadlines += 1
                    }
                }
                let topics = TeachingPlanParser.weeklyTopics(in: text)
                if !topics.isEmpty { UserDefaults.standard.set(topics.map { "\($0.week)|\($0.topic)" }, forKey: "uni.topics.\(code)") }
            }

            // Index the file's text for search, Ask Ninth and flashcards.
            let record = NoteRecord(path: "@uni/\(rel)", ninthID: nil, type: "material", title: file.deletingPathExtension().lastPathComponent,
                                    body: String(text.prefix(60_000)), subject: code, status: nil, due: nil, created: Date(timeIntervalSince1970: mtime),
                                    modified: mtime, folder: "@uni/" + (rel as NSString).deletingLastPathComponent)
            let chunks = NoteIndexer.chunks(of: record)
            let vectors = chunks.map { Embeddings.vector(for: $0).map(Embeddings.data) }
            _ = try? await db.writer.write { db in
                try record.save(db)
                try ChunkRecord.filter(Column("notePath") == record.path).deleteAll(db)
                for (i, c) in chunks.enumerated() { var ch = ChunkRecord(id: nil, notePath: record.path, idx: i, text: c, vector: vectors[i]); try ch.insert(db) }
            }
            report.indexed += 1
            done[rel] = mtime
        }
        UserDefaults.standard.set(done, forKey: Self.doneKey)
        if report.files > 0 {
            Log.notice("Uni import: \(report.files) files, \(report.subjects) subjects, \(report.assessments) assessments, \(report.deadlines) deadlines", category: "uni")
            UserDefaults.standard.set(Date(), forKey: "uni.lastImport")
        }
        await uni.reload()
        return report
    }

    nonisolated static func listFiles(_ root: URL) -> [URL] {
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                                                     options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var out: [URL] = []
        for case let url as URL in e {
            guard DocumentText.supported.contains(url.pathExtension.lowercased()) else { continue }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > 40_000_000 { continue }
            out.append(url)
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Monday of the week 4 weeks ago if unknown — refined when calendar classes exist.
    nonisolated static func guessChapterStart(now: Date) -> Date {
        let cal = ReminderPlanner.calendar
        let monday = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return cal.date(byAdding: .day, value: -28, to: monday) ?? monday
    }
}

/// Keeps a snapshot of upcoming classes and alerts on replacements / cancellations / moves.
@MainActor
enum ClassChangeWatcher {
    private static let key = "uni.classSnapshot"
    private static let changesKey = "uni.recentChanges"

    static var recentChanges: [String] { UserDefaults.standard.stringArray(forKey: changesKey) ?? [] }

    static func check(upcoming: [CalendarService.Upcoming], isClass: (String) -> Bool) async {
        let now = Date()
        let horizon = now.addingTimeInterval(14 * 86_400)
        let current = upcoming.filter { !$0.isAllDay && $0.start < horizon && (isClass($0.title) || ClassChangeDetector.isCancelledTitle($0.title)) }
            .map { ClassChangeDetector.Snapshot(key: ($0.id.components(separatedBy: "@").first ?? $0.id) + "@" + NoteDate.format($0.start, includeTime: false),
                                                title: $0.title, start: $0.start, location: $0.location) }
        let old: [ClassChangeDetector.Snapshot] = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([ClassChangeDetector.Snapshot].self, from: $0) } ?? []
        if let data = try? JSONEncoder().encode(current) { UserDefaults.standard.set(data, forKey: key) }
        guard !old.isEmpty else { return }
        // Only compare within the window both snapshots cover.
        let oldWindow = old.filter { $0.start < horizon }
        let changes = ClassChangeDetector.diff(old: oldWindow, new: current, now: now)
        guard !changes.isEmpty else { return }
        var log = recentChanges
        for c in changes.prefix(5) {
            log.insert("\(NoteDate.format(now, includeTime: true).replacingOccurrences(of: "T", with: " ")) · \(c.message)", at: 0)
            let content = UNMutableNotificationContent()
            content.title = "Timetable change"
            content.body = c.message
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "class.change.\(UUID().uuidString)", content: content, trigger: nil))
        }
        UserDefaults.standard.set(Array(log.prefix(20)), forKey: changesKey)
        Log.notice("Timetable changes: \(changes.count)", category: "uni")
    }
}
