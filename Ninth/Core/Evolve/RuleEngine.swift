import Foundation
import Observation
import UserNotifications

/// Rules (CLAUDE.md §9.1): if-this-then-that, stored as a fenced YAML block in
/// `Ninth/Brain/Rules.md` so Nines can read and edit them in Obsidian.
///
/// ```yaml
/// - trigger: workout          # capture | workout | deadline_done | daily | focus_done
///   action: notify            # notify | say | xp | task
///   text: Stretch for 5 minutes!
/// - trigger: capture
///   capture_type: song_idea
///   action: xp
///   amount: 5
/// - trigger: daily
///   time: "21:30"
///   action: notify
///   text: Pack your bag for tomorrow
/// ```
struct Rule: Equatable, Sendable, Identifiable {
    enum Trigger: String, CaseIterable, Sendable { case capture, workout, deadlineDone = "deadline_done", daily, focusDone = "focus_done" }
    enum Action: String, CaseIterable, Sendable { case notify, say, xp, task }

    var trigger: Trigger
    var captureType: CaptureKind?
    var time: String?
    var action: Action
    var text: String
    var amount: Int = 5

    var id: String { "\(trigger.rawValue)|\(captureType?.rawValue ?? "")|\(time ?? "")|\(action.rawValue)|\(text)" }

    var summary: String {
        let when: String = switch trigger {
        case .capture: "When you capture \(captureType.map { "a \($0.label.lowercased())" } ?? "anything")"
        case .workout: "After every workout"
        case .deadlineDone: "When you finish a deadline"
        case .daily: "Every day at \(time ?? "?")"
        case .focusDone: "After a focus session"
        }
        let then: String = switch action {
        case .notify: "remind you: “\(text)”"
        case .say: "Ninth says: “\(text)”"
        case .xp: "+\(amount) XP"
        case .task: "add task “\(text)”"
        }
        return "\(when), \(then)."
    }

    var yaml: String {
        var lines = ["- trigger: \(trigger.rawValue)"]
        if let captureType { lines.append("  capture_type: \(captureType.rawValue)") }
        if let time { lines.append("  time: \"\(time)\"") }
        lines.append("  action: \(action.rawValue)")
        if action == .xp { lines.append("  amount: \(amount)") }
        if !text.isEmpty { lines.append("  text: \(MarkdownNote.quoteIfNeeded(text))") }
        return lines.joined(separator: "\n")
    }
}

enum RuleParser {
    /// Parses every ```yaml block in Rules.md. Invalid rules are skipped (and reported).
    static func parse(_ markdown: String) -> (rules: [Rule], errors: [String]) {
        var rules: [Rule] = [], errors: [String] = []
        var inBlock = false
        var current: [String: String] = [:]
        func flush() {
            guard !current.isEmpty else { return }
            if let r = rule(from: current) { rules.append(r) } else { errors.append("Skipped rule: \(current)") }
            current = [:]
        }
        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if inBlock { flush() }
                let lang = line.dropFirst(3).lowercased()
                inBlock = inBlock ? false : (lang == "yaml" || lang == "yml")
                continue
            }
            guard inBlock, !line.isEmpty, !line.hasPrefix("#") else { continue }
            var kv = line
            if kv.hasPrefix("- ") { flush(); kv = String(kv.dropFirst(2)) }
            guard let colon = kv.firstIndex(of: ":") else { continue }
            let key = kv[..<colon].trimmingCharacters(in: .whitespaces)
            var value = kv[kv.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if let hash = value.range(of: " #"), !value.hasPrefix("\"") { value = String(value[..<hash.lowerBound]) }
            current[key] = MarkdownNote.unquote(value)
        }
        flush()
        return (rules, errors)
    }

    static func rule(from d: [String: String]) -> Rule? {
        guard let t = d["trigger"].flatMap(Rule.Trigger.init(rawValue:)),
              let a = d["action"].flatMap(Rule.Action.init(rawValue:)) else { return nil }
        let text = d["text"] ?? ""
        if a != .xp && text.isEmpty { return nil }
        if t == .daily {
            guard let time = d["time"], time.range(of: "^\\d{1,2}:\\d{2}$", options: .regularExpression) != nil else { return nil }
        }
        return Rule(trigger: t, captureType: d["capture_type"].flatMap(CaptureKind.init(rawValue:)), time: d["time"],
                    action: a, text: text, amount: min(50, max(1, Int(d["amount"] ?? "5") ?? 5)))
    }

    /// Plain-English → rule, without the model, for the common shapes.
    static func fromSentence(_ s: String) -> Rule? {
        let lower = s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        func textAfter(_ markers: [String]) -> String? {
            for m in markers { if let r = lower.range(of: m) { return String(lower[r.upperBound...]).trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) } }
            return nil
        }
        // "remind me to stretch after every jog / workout / run / gym"
        if ["after every", "after each", "after my", "whenever i finish a"].contains(where: lower.contains),
           ["jog", "run", "workout", "gym", "training"].contains(where: lower.contains),
           let what = textAfter(["remind me to ", "tell me to "]).map({ $0.components(separatedBy: " after").first ?? $0 }), !what.isEmpty {
            return Rule(trigger: .workout, action: .notify, text: what.prefix(1).uppercased() + what.dropFirst())
        }
        // "every day at 9:30pm remind me to pack my bag"
        if lower.contains("every day") || lower.contains("everyday") || lower.contains("daily"),
           let time = clock(in: lower), let what = textAfter(["remind me to ", "tell me to ", "remind me "]), !what.isEmpty {
            return Rule(trigger: .daily, time: time, action: .notify, text: what.prefix(1).uppercased() + what.dropFirst())
        }
        // "when I finish a deadline say ..."
        if lower.contains("finish") && (lower.contains("deadline") || lower.contains("assignment")),
           let what = textAfter(["say ", "tell me "]), !what.isEmpty {
            return Rule(trigger: .deadlineDone, action: .say, text: what)
        }
        // "give me xp when I capture a song idea"
        if lower.contains("xp"), lower.contains("capture") {
            let kind = CaptureKind.allCases.first { lower.contains($0.label.lowercased()) }
            return Rule(trigger: .capture, captureType: kind, action: .xp, text: "")
        }
        return nil
    }

    /// "9:30pm" / "21:30" / "9pm" → "21:30"
    static func clock(in s: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?"),
              let m = re.matches(in: s, range: NSRange(s.startIndex..., in: s)).first(where: { $0.range(at: 2).location != NSNotFound || $0.range(at: 3).location != NSNotFound }) else { return nil }
        func g(_ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
        guard var h = Int(g(1) ?? "") else { return nil }
        let min = Int(g(2) ?? "0") ?? 0
        if g(3) == "pm" && h < 12 { h += 12 }
        if g(3) == "am" && h == 12 { h = 0 }
        guard h < 24, min < 60 else { return nil }
        return String(format: "%02d:%02d", h, min)
    }
}

/// Evaluates rules on app events.
@MainActor
@Observable
final class RuleEngine {
    private(set) var rules: [Rule] = []
    private(set) var errors: [String] = []
    /// A line the creature should say next time Home is visible.
    var pendingLine: String?

    private let vault: VaultStore
    private let creature: CreatureStore
    private let models: ModelManager
    static let path = "Ninth/Brain/Rules.md"

    init(vault: VaultStore, creature: CreatureStore, models: ModelManager) {
        self.vault = vault
        self.creature = creature
        self.models = models
    }

    func reload() async {
        let text = (try? await vault.io.readText(Self.path)) ?? ""
        let parsed = RuleParser.parse(text)
        rules = parsed.rules
        errors = parsed.errors
        await scheduleDaily()
    }

    enum Event { case capture(CaptureKind), workout, deadlineDone, focusDone }

    func handle(_ event: Event) async {
        for rule in rules {
            switch (rule.trigger, event) {
            case (.capture, .capture(let k)) where rule.captureType == nil || rule.captureType == k: await perform(rule)
            case (.workout, .workout), (.deadlineDone, .deadlineDone), (.focusDone, .focusDone): await perform(rule)
            default: continue
            }
        }
    }

    private func perform(_ rule: Rule) async {
        Log.info("Rule fired: \(rule.summary)", category: "rules")
        switch rule.action {
        case .notify:
            let c = UNMutableNotificationContent()
            c.title = "Ninth"
            c.body = rule.text
            c.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rule.\(UUID().uuidString)", content: c,
                                                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
        case .say:
            pendingLine = rule.text
        case .xp:
            creature.award([.bond: rule.amount], reason: "rule")
        case .task:
            var note = MarkdownNote()
            note["ninth_id"] = NinthID.make()
            note["type"] = "task"
            note["status"] = "open"
            note["created"] = NoteDate.format(Date(), includeTime: true)
            note["source"] = "rule"
            note.body = "# \(rule.text)\n"
            _ = try? await vault.io.createNote(note, folder: "Tasks", title: rule.text)
        }
    }

    /// Daily rules become repeating local notifications.
    private func scheduleDaily() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("rule.daily.") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        for (i, rule) in rules.enumerated() where rule.trigger == .daily && rule.action == .notify {
            guard let time = rule.time, let h = Int(time.prefix(2).filter(\.isNumber)), let m = Int(time.suffix(2)) else { continue }
            let c = UNMutableNotificationContent()
            c.title = "Ninth"
            c.body = rule.text
            c.sound = .default
            var comps = DateComponents(); comps.hour = h; comps.minute = m
            try? await center.add(UNNotificationRequest(identifier: "rule.daily.\(i)", content: c,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)))
        }
    }

    /// "Teach Ninth": sentence → rule (model with grammar when available, else patterns),
    /// validated, then appended to Rules.md. The model may only write rules, never code.
    func learn(_ sentence: String) async -> Rule? {
        var rule = RuleParser.fromSentence(sentence)
        if rule == nil, models.hasModel {
            let system = await PromptLibrary.load("rule", vault: vault.io)
            if let json = await models.complete([ChatMessage(role: .system, content: system), ChatMessage(role: .user, content: sentence)],
                                                maxTokens: 120, temperature: 0.2, grammar: Grammars.rule),
               let data = json.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
                var d = obj
                if d["capture_type"]?.isEmpty == true { d["capture_type"] = nil }
                if d["time"]?.isEmpty == true { d["time"] = nil }
                rule = RuleParser.rule(from: d)
            }
        }
        guard let rule else { return nil }
        await append(rule)
        return rule
    }

    func append(_ rule: Rule) async {
        let block = "\n```yaml\n\(rule.yaml)\n```\n"
        try? await vault.io.append(block, to: Self.path, header: "# Rules\n\nIf-this-then-that rules Ninth follows.\n")
        await reload()
    }
}
