import Foundation

/// What a captured thing is. Raw values are the `type:` written to the vault.
enum CaptureKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case task, deadline, event, note, idea
    case songIdea = "song_idea"
    case place, person, expense, workout, food, journal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .task: "Task"
        case .deadline: "Deadline"
        case .event: "Event"
        case .note: "Note"
        case .idea: "Idea"
        case .songIdea: "Song idea"
        case .place: "Place to try"
        case .person: "Person"
        case .expense: "Spend"
        case .workout: "Workout"
        case .food: "Food"
        case .journal: "Journal"
        }
    }

    var symbol: String {
        switch self {
        case .task: "checkmark.circle"
        case .deadline: "flag.checkered"
        case .event: "calendar"
        case .note: "note.text"
        case .idea: "lightbulb"
        case .songIdea: "guitars"
        case .place: "mappin.and.ellipse"
        case .person: "person"
        case .expense: "creditcard"
        case .workout: "figure.run"
        case .food: "fork.knife"
        case .journal: "book"
        }
    }

    /// Kinds where a date means "remind me".
    var usesDue: Bool { [.task, .deadline, .event].contains(self) }
}

/// The router's proposal, shown on the confirm card and editable before saving.
struct CaptureDraft: Sendable, Equatable {
    var text: String
    var kind: CaptureKind
    var title: String
    var due: Date?
    var dueHasTime: Bool
    var subject: String?
    var amount: Decimal?
    var people: [String]
    /// 0...1. Below `CaptureRouter.inboxThreshold` the item also lands in the Inbox.
    var confidence: Double
}

/// Deterministic first pass of the capture router (CLAUDE.md §7.2): keyword rules,
/// date detection, money and subject extraction. The LLM only gets involved for
/// low-confidence cases (later), and this always works without it.
struct CaptureRouter: Sendable {
    static let inboxThreshold = 0.2

    /// Date detection (injectable for tests).
    var detectDate: @Sendable (String, Date) -> DateMatch? = CaptureRouter.systemDateDetector

    struct DateMatch: Sendable, Equatable {
        var date: Date
        var hasTime: Bool
        var range: Range<String.Index>
    }

    // Keyword weights per kind. Phrases are matched on word boundaries, lowercased.
    static let rules: [CaptureKind: [(String, Double)]] = [
        .deadline: [("due", 3), ("deadline", 3), ("submit", 3), ("submission", 3), ("assignment", 2.5),
                    ("quiz", 2.5), ("exam", 2.5), ("midterm", 2.5), ("final exam", 3), ("test", 1.5),
                    ("lab report", 2.5), ("presentation", 2), ("project", 1.5), ("report", 1.5), ("tutorial", 1.0)],
        .event: [("meet", 2), ("meeting", 2.5), ("class", 1.5), ("lecture", 2), ("appointment", 3),
                 ("dinner with", 2.5), ("lunch with", 2.5), ("hangout", 2), ("party", 2), ("concert", 2.5),
                 ("date with", 2.5), ("birthday", 1.5), ("flight", 2.5), ("interview", 2.5)],
        .task: [("remind me", 3), ("todo", 3), ("to do", 2), ("need to", 2), ("gotta", 2), ("must", 1.5),
                ("buy", 2), ("call", 1.5), ("email", 1.5), ("text", 1), ("pay", 2), ("book", 1.5),
                ("pick up", 2), ("return", 1.5), ("print", 2), ("clean", 1.5), ("don't forget", 3), ("dont forget", 3)],
        .expense: [("spent", 3), ("paid", 3), ("cost", 2), ("bought", 2.5)],
        .workout: [("gym", 3), ("jog", 3), ("jogged", 3), ("ran", 2), ("run", 1.5), ("workout", 3),
                   ("lifted", 3), ("leg day", 3), ("push day", 3), ("pull day", 3), ("bench", 2), ("squat", 2),
                   ("deadlift", 2.5), ("cardio", 2.5), ("walked", 1.5), ("swim", 2.5), ("km", 1.5)],
        .food: [("ate", 3), ("makan", 3), ("lunch", 1.5), ("dinner", 1.5), ("breakfast", 2), ("supper", 2),
                ("tasted", 2), ("delicious", 2), ("sedap", 2.5), ("meal", 1.5)],
        .place: [("wanna try", 3), ("want to try", 3), ("should try", 3), ("must try", 3), ("new cafe", 3),
                 ("restaurant", 2), ("cafe", 2), ("kopitiam", 2.5), ("mamak", 2), ("place called", 3), ("spot", 1.5)],
        .songIdea: [("riff", 3), ("chord", 3), ("chords", 3), ("lyric", 3), ("lyrics", 3), ("melody", 3),
                    ("song", 2), ("hook", 2), ("verse", 2.5), ("chorus", 2.5), ("bpm", 3), ("tuning", 2.5),
                    ("shoegaze", 2), ("progression", 2.5)],
        .idea: [("idea", 2.5), ("what if", 3), ("app idea", 3.5), ("could build", 3), ("could make", 2.5),
                ("startup", 2), ("feature", 1.5), ("prank", 2)],
        .person: [("'s birthday", 2.5), ("met ", 2), ("number is", 3), ("likes", 1.5), ("allergic", 2.5)],
        .journal: [("today i", 3), ("feeling", 2.5), ("i feel", 3), ("felt", 2), ("tired", 1.5), ("happy", 1.5),
                   ("sad", 1.5), ("stressed", 2.5), ("dear diary", 4), ("grateful", 2.5), ("mood", 2)],
        .note: [("note", 1.5), ("remember that", 2), ("fyi", 2), ("password hint", 2), ("wifi", 1.5)],
    ]

    func route(_ rawText: String, now: Date = Date()) -> CaptureDraft {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = CaptureRouter.normalizeSlang(text)
        let lower = " " + normalized.lowercased() + " "

        var scores: [CaptureKind: Double] = [:]
        for (kind, phrases) in CaptureRouter.rules {
            for (phrase, weight) in phrases where CaptureRouter.containsPhrase(lower, phrase) {
                scores[kind, default: 0] += weight
            }
        }

        let amount = CaptureRouter.extractAmount(normalized)
        if amount != nil { scores[.expense, default: 0] += 3 }

        let dateMatch = detectDate(normalized, now)
        if dateMatch != nil {
            scores[.deadline, default: 0] += scores[.deadline] != nil ? 1.5 : 0
            scores[.event, default: 0] += scores[.event] != nil ? 1 : 0
            scores[.task, default: 0] += 0.75
        }
        let subject = CaptureRouter.extractSubject(normalized)
        if subject != nil { scores[.deadline, default: 0] += scores[.deadline] != nil ? 1 : 0.5 }

        // Spending on food is still a spend; a food log without a price is food.
        if amount != nil, scores[.food] != nil { scores[.food, default: 0] -= 1 }

        let ranked = scores.filter { $0.value > 0 }.sorted { $0.value > $1.value || ($0.value == $1.value && $0.key.priority < $1.key.priority) }
        var kind: CaptureKind
        var confidence: Double
        if let best = ranked.first {
            kind = best.key
            let second = ranked.dropFirst().first?.value ?? 0
            confidence = min(1, (best.value - second + 1) / (best.value + 2))
        } else {
            kind = .note
            confidence = text.count > 120 ? 0.4 : 0.1
        }
        // A bare date with nothing else is most likely a task ("call mum tmr").
        if ranked.first == nil, dateMatch != nil {
            kind = .task
            confidence = 0.4
        }

        let title = CaptureRouter.makeTitle(from: normalized, removing: kind.usesDue ? dateMatch?.range : nil)
        return CaptureDraft(
            text: text,
            kind: kind,
            title: title,
            due: kind.usesDue ? dateMatch?.date : nil,
            dueHasTime: dateMatch?.hasTime ?? false,
            subject: subject,
            amount: kind == .expense ? amount : nil,
            people: CaptureRouter.extractPeople(normalized),
            confidence: confidence
        )
    }

    // MARK: - Helpers

    static func normalizeSlang(_ text: String) -> String {
        var s = text
        let replacements: [(String, String)] = [
            ("tmrw", "tomorrow"), ("tmr", "tomorrow"), ("tmw", "tomorrow"), ("2moro", "tomorrow"),
            ("2day", "today"), ("tdy", "today"), ("tonite", "tonight"), ("nite", "night"),
            ("asgmt", "assignment"), ("assgn", "assignment"), ("wk", "week"), ("nxt", "next"),
        ]
        for (from, to) in replacements {
            s = s.replacingOccurrences(of: "\\b\(from)\\b", with: to, options: [.regularExpression, .caseInsensitive])
        }
        return s
    }

    static func containsPhrase(_ paddedLower: String, _ phrase: String) -> Bool {
        if phrase.hasPrefix("'") || phrase.hasSuffix(" ") { return paddedLower.contains(phrase) }
        let escaped = NSRegularExpression.escapedPattern(for: phrase)
        return paddedLower.range(of: "(?<![a-z0-9])\(escaped)(?![a-z0-9])", options: .regularExpression) != nil
    }

    /// "RM12", "rm 12.50", "12 ringgit", "$5".
    static func extractAmount(_ text: String) -> Decimal? {
        let patterns = [
            "(?i)\\b(?:rm|myr)\\s?(\\d+(?:[.,]\\d{1,2})?)",
            "(?i)(\\d+(?:[.,]\\d{1,2})?)\\s?(?:rm|ringgit|myr)\\b",
            "\\$\\s?(\\d+(?:[.,]\\d{1,2})?)",
        ]
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r = Range(m.range(at: 1), in: text) else { continue }
            return Decimal(string: text[r].replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }

    /// MMU-style subject codes ("TSE2231") or short all-caps course names ("DSA", "OOP").
    static func extractSubject(_ text: String) -> String? {
        if let r = text.range(of: "\\b[A-Z]{3}\\d{4}\\b", options: .regularExpression) {
            return String(text[r])
        }
        let ignore: Set<String> = ["I", "OK", "RM", "MYR", "AM", "PM", "LOL", "OMG", "TBH", "FYI", "ASAP", "MMU", "UNI", "TODO", "BPM", "KM", "PC", "AI", "ID"]
        let pattern = "\\b[A-Z]{2,5}\\b"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range, in: text) else { continue }
            let token = String(text[r])
            if !ignore.contains(token) { return token }
        }
        return nil
    }

    /// Capitalised names after "with"/"for"/"call"/"text"/"met" ("dinner with Aisyah").
    static func extractPeople(_ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "\\b(?:with|call|text|met|ask|tell|for)\\s+([A-Z][a-z]+)") else { return [] }
        let skip: Set<String> = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Today", "Tomorrow", "The", "My", "A", "An"]
        var names: [String] = []
        for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range(at: 1), in: text) else { continue }
            let name = String(text[r])
            if !skip.contains(name), !names.contains(name) { names.append(name) }
        }
        return names
    }

    static func makeTitle(from text: String, removing dateRange: Range<String.Index>?) -> String {
        var s = text
        if let dateRange, dateRange.lowerBound >= s.startIndex, dateRange.upperBound <= s.endIndex {
            s.removeSubrange(dateRange)
        }
        let leading = ["remind me to ", "remind me ", "don't forget to ", "dont forget to ", "i need to ", "need to ",
                       "gotta ", "todo: ", "todo ", "note: ", "idea: ", "note to self: ", "note to self "]
        for prefix in leading where s.lowercased().hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count))
            break
        }
        // Tidy dangling connectors left by removing the date ("due on", "by").
        for _ in 0..<2 {
            s = s.replacingOccurrences(of: "\\s+(?:on|by|at|this|next|due|due on|due by)\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
        }
        s = s.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression)
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:-"))
        if s.count > 80 { s = String(s.prefix(77)) + "…" }
        guard let first = s.first else { return text.isEmpty ? "Untitled" : String(text.prefix(80)) }
        return first.uppercased() + s.dropFirst()
    }

    /// NSDataDetector-based date finding. Dates without a time land at 9:00 (tasks)
    /// or 23:59 for deadlines later in the pipeline.
    @Sendable static func systemDateDetector(_ text: String, _ now: Date) -> DateMatch? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = detector.firstMatch(in: text, options: [], range: range),
              let date = match.date,
              let r = Range(match.range, in: text) else { return nil }
        let phrase = text[r].lowercased()
        let hasTime = phrase.range(of: "\\d\\s?(am|pm)|\\d:\\d\\d|noon|midnight|tonight|morning|evening|afternoon", options: .regularExpression) != nil
        return DateMatch(date: date, hasTime: hasTime, range: r)
    }
}

private extension CaptureKind {
    /// Tie-breaker when scores are equal: more actionable kinds win.
    var priority: Int {
        switch self {
        case .deadline: 0
        case .event: 1
        case .task: 2
        case .expense: 3
        case .workout: 4
        case .songIdea: 5
        case .place: 6
        case .food: 7
        case .idea: 8
        case .person: 9
        case .journal: 10
        case .note: 11
        }
    }
}
