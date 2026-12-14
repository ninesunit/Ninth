import AppIntents
import Foundation

/// Siri + Shortcuts (CLAUDE.md §7.2 / Phase 9). They run in the app process, so they work
/// even though the App Group isn't granted by the signing service.
struct AddToNinthIntent: AppIntent {
    static var title: LocalizedStringResource { "Add to Ninth" }
    static var description: IntentDescription { IntentDescription("Tell Ninth anything — it files it, sets reminders and gives your creature XP.") }

    @Parameter(title: "What", requestValueDialog: "What should I remember?")
    var text: String

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$text) to Ninth") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = AppContainer.shared
        let draft = await container.capture.proposeSmart(text)
        guard let saved = await container.capture.save(draft) else {
            return .result(dialog: "Couldn't save that, sorry. Open Ninth and try again.")
        }
        var line = "Got it — filed as \(saved.kind.label.lowercased())"
        if let due = draft.due { line += ", \(ReminderPlanner.describe(due, hasTime: draft.dueHasTime, now: Date()))" }
        if saved.remindersScheduled > 0 { line += ". I'll remind you" }
        return .result(dialog: IntentDialog(stringLiteral: line + "."))
    }
}

struct WhatsNextIntent: AppIntent {
    static var title: LocalizedStringResource { "What's next" }
    static var description: IntentDescription { IntentDescription("Your next class and what's due soon.") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = AppContainer.shared
        await c.calendar.refresh(vault: nil, importBridge: false)
        await c.index.refresh(vault: c.vault)
        var parts: [String] = []
        if let line = c.calendar.nextClassLine { parts.append("Next up: \(line).") } else { parts.append("Nothing on the calendar coming up.") }
        if let due = c.index.dueSoon(within: 7).first, let d = due.due {
            parts.append("Due soon: \(due.title), \(ReminderPlanner.describe(d, hasTime: due.dueHasTime, now: Date())).")
        }
        return .result(dialog: IntentDialog(stringLiteral: parts.joined(separator: " ")))
    }
}

struct LogSpendIntent: AppIntent {
    static var title: LocalizedStringResource { "Log a spend" }

    @Parameter(title: "Amount (RM)") var amount: Double
    @Parameter(title: "What for", default: "Spend") var label: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let c = AppContainer.shared
        await c.life.logSpend(amount: amount, label: label)
        return .result(dialog: IntentDialog(stringLiteral: "Logged RM\(MoneyMath.format(amount)). RM\(MoneyMath.format(c.life.safeToSpendToday.rounded())) safe to spend today."))
    }
}

struct StartFocusIntent: AppIntent {
    static var title: LocalizedStringResource { "Start focus" }

    @Parameter(title: "Minutes", default: 25) var minutes: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await AppContainer.shared.focus.start(minutes: max(5, min(120, minutes)), kind: .study, subject: nil)
        return .result(dialog: IntentDialog(stringLiteral: "Focus on. \(minutes) minutes — I'll wait with you."))
    }
}

struct NinthShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddToNinthIntent(), phrases: ["Add to \(.applicationName)", "Tell \(.applicationName)", "Remember with \(.applicationName)"],
                    shortTitle: "Add to Ninth", systemImageName: "plus.bubble")
        AppShortcut(intent: WhatsNextIntent(), phrases: ["What's next in \(.applicationName)", "Ask \(.applicationName) what's next"],
                    shortTitle: "What's next", systemImageName: "calendar")
        AppShortcut(intent: LogSpendIntent(), phrases: ["Log a spend in \(.applicationName)"],
                    shortTitle: "Log spend", systemImageName: "creditcard")
        AppShortcut(intent: StartFocusIntent(), phrases: ["Start focus with \(.applicationName)"],
                    shortTitle: "Focus", systemImageName: "timer")
    }
}
