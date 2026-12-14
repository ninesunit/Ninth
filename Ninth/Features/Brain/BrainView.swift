import SwiftUI
import Charts
import GRDB

/// Brain: Ask Ninth, universal search, Inbox, Coming up, On this day, pattern insights.
struct BrainView: View {
    @Environment(AppContainer.self) private var container
    @State private var query = ""
    @State private var results: [BrainSearch.Hit] = []
    @State private var searching = false

    var body: some View {
        Dashboard {
            NavigationLink { AskNinthView() } label: {
                HStack(spacing: 14) {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill").font(.title).foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ask Ninth").font(.title3.bold())
                        Text("“When's my DSA quiz?” · “What did I say about that cafe?”").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .card(tint: Theme.accent)
            }
            .buttonStyle(.plain)

            searchBox
            if !query.isEmpty {
                if results.isEmpty && !searching {
                    EmptyState(symbol: "magnifyingglass", title: "Nothing yet", message: "No notes match “\(query)”.")
                }
                ForEach(results) { hit in
                    NavigationLink { NoteView(path: hit.path) } label: { SearchHitRow(hit: hit) }
                        .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 10) {
                    NavigationLink { InboxView() } label: {
                        QuickAction(symbol: "tray", title: "Inbox", badge: container.index.inbox.count)
                    }
                    NavigationLink { DueListView() } label: {
                        QuickAction(symbol: "flag.checkered", title: "Coming up", badge: container.index.dueSoon(within: 7).count)
                    }
                    NavigationLink { JournalListView() } label: {
                        QuickAction(symbol: "book", title: "Journal", badge: 0)
                    }
                }
                .buttonStyle(.plain)

                if !container.journal.onThisDay.isEmpty {
                    SectionHeader("On this day", symbol: "clock.arrow.circlepath")
                    ForEach(container.journal.onThisDay) { item in
                        NavigationLink { NoteView(path: item.note.path) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.label.uppercased()).font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
                                Text(item.note.title).font(.headline)
                                Text(item.note.body.prefix(120)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            .card()
                        }
                        .buttonStyle(.plain)
                    }
                }

                SectionHeader("Patterns", symbol: "chart.xyaxis.line")
                if container.journal.insights.isEmpty {
                    Text("Ninth needs a couple of weeks of your data before it spots patterns. Keep capturing and moving.")
                        .font(.subheadline).foregroundStyle(.secondary).card()
                }
                ForEach(container.journal.insights) { insight in
                    InsightCard(insight: insight)
                }
            }
        }
        .navigationTitle("Brain")
        .task(id: query) {
            searching = true
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            results = await container.search.search(query)
            searching = false
        }
        .refreshable { await container.refresh(force: true) }
    }

    private var searchBox: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search everything…", text: $query)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.cardBackground))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
    }
}

struct SearchHitRow: View {
    var hit: BrainSearch.Hit
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(hit.title).font(.headline)
                Spacer()
                if let t = hit.type, let kind = CaptureKind(rawValue: t) {
                    Image(systemName: kind.symbol).foregroundStyle(Theme.color(for: kind))
                }
            }
            Text(hit.snippet).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Text(hit.path).font(.caption2.monospaced()).foregroundStyle(.tertiary)
        }
        .card()
    }
}

struct InsightCard: View {
    @Environment(AppContainer.self) private var container
    var insight: JournalService.Insight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: insight.symbol).foregroundStyle(Theme.accent)
                Text(insight.title).font(.headline)
                Spacer()
                Menu {
                    Button("Pin") { Task { await container.journal.setInsight(insight.id, pinned: true) } }
                    Button("Dismiss", role: .destructive) { Task { await container.journal.setInsight(insight.id, dismissed: true) } }
                } label: { Image(systemName: "ellipsis").padding(6) }
            }
            Text(insight.detail).font(.subheadline).foregroundStyle(.secondary)
            if insight.points.count > 1 {
                Chart(Array(insight.points.enumerated()), id: \.offset) { p in
                    BarMark(x: .value("i", p.offset), y: .value("v", p.element))
                        .foregroundStyle(Theme.accent.gradient)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 60)
            }
        }
        .card()
    }
}

/// Read-only note viewer (Markdown rendered by the system).
struct NoteView: View {
    @Environment(AppContainer.self) private var container
    var path: String
    @State private var note: MarkdownNote?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let note {
                    if !note.keys.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(note.keys.filter { !["ninth_id", "created", "updated"].contains($0) }, id: \.self) { k in
                                HStack(alignment: .top) {
                                    Text(k).font(.caption.monospaced()).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                                    Text(note[k] ?? note.list(k).joined(separator: ", ")).font(.caption)
                                }
                            }
                        }
                        .card()
                    }
                    Text((try? AttributedString(markdown: note.body, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(note.body))
                        .textSelection(.enabled)
                } else {
                    ProgressView()
                }
                Text(path).font(.caption2.monospaced()).foregroundStyle(.tertiary)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle((path as NSString).lastPathComponent.replacingOccurrences(of: ".md", with: ""))
        .navigationBarTitleDisplayMode(.inline)
        .task { note = try? await container.vault.io.readNote(path) }
    }
}

struct JournalListView: View {
    @Environment(AppContainer.self) private var container
    @State private var entries: [NoteRecord] = []

    var body: some View {
        List {
            if entries.isEmpty {
                Text("Journal entries and Ninth's nightly recaps show up here.").foregroundStyle(.secondary)
            }
            ForEach(entries) { e in
                NavigationLink { NoteView(path: e.path) } label: {
                    VStack(alignment: .leading) {
                        Text(e.title).font(.headline)
                        Text(e.body.prefix(100)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
        }
        .navigationTitle("Journal")
        .task {
            entries = (try? await container.db.reader.read { db in
                try NoteRecord.filter(sql: "folder LIKE 'Journal%'").order(sql: "path DESC").limit(120).fetchAll(db)
            }) ?? []
        }
    }
}
