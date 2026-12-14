import SwiftUI

/// Things Ninth wasn't sure about (Ninth/Inbox.md). Tick to clear, or re-capture.
struct InboxView: View {
    @Environment(AppContainer.self) private var container
    @State private var recapture: String?

    var body: some View {
        List {
            if container.index.inbox.isEmpty {
                Text("Inbox zero. Ninth filed everything 👌").foregroundStyle(.secondary)
            }
            ForEach(container.index.inbox) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.text)
                    HStack {
                        Button("Done") { Task { await container.index.tickInbox(entry, vault: container.vault) } }
                            .buttonStyle(.bordered)
                        Button("File it properly") { recapture = Self.plainText(entry.text) }
                            .buttonStyle(.bordered)
                    }
                    .font(.footnote)
                }
            }
        }
        .navigationTitle("Inbox")
        .refreshable { await container.index.refresh(vault: container.vault) }
        .sheet(item: Binding(get: { recapture.map { IdentifiedText(text: $0) } }, set: { recapture = $0?.text })) { t in
            CaptureSheet(initialText: t.text)
        }
    }

    /// Strips the "_(stamp, guessed x)_ → [[link]]" suffix Ninth adds.
    nonisolated static func plainText(_ line: String) -> String {
        if let r = line.range(of: " _(") { return String(line[..<r.lowerBound]) }
        return line
    }
}

struct IdentifiedText: Identifiable {
    var text: String
    var id: String { text }
}

/// Open tasks / deadlines / events, soonest first. Swipe to finish (+XP).
struct DueListView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        List {
            let items = container.index.openItems.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) }
            if items.isEmpty {
                Text("Nothing open. Suspiciously productive.").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                ItemRow(item: item)
                    .swipeActions(edge: .leading) {
                        Button("Done") { Task { await container.capture.complete(item) } }.tint(.green)
                    }
            }
        }
        .navigationTitle("Coming up")
        .refreshable { await container.index.refresh(vault: container.vault) }
    }
}

struct ItemRow: View {
    var item: VaultItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.kind.symbol)
                .foregroundStyle(Theme.color(for: item.kind))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.body.weight(.medium))
                HStack(spacing: 6) {
                    if let due = item.due {
                        Text(ReminderPlanner.describe(due, hasTime: item.dueHasTime, now: Date()))
                            .foregroundStyle(due < Date() ? Theme.rose : .secondary)
                    }
                    if let subject = item.subject { Text("· \(subject)").foregroundStyle(.secondary) }
                    if item.source?.hasPrefix("calendar") == true { Image(systemName: "calendar.badge.plus").foregroundStyle(.secondary) }
                }
                .font(.caption)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
