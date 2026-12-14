import SwiftUI

/// The Ninth screen (CLAUDE.md §7.1): creature, Now card, big capture button, quick actions.
struct HomeView: View {
    @Environment(AppContainer.self) private var container
    @State private var showCapture = false
    @State private var captureWithVoice = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                ForEach(container.modules.homeCards) { card in
                    switch card {
                    case .hero: HeroCard()
                    case .now: nowCard
                    case .quests: QuestsCard()
                    case .capture: captureButton
                    case .actions: quickActions
                    }
                }
                if let note = CrashBreadcrumbs.shared.previousSessionNote {
                    Label(note, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .card()
                }
            }
            .padding()
        }
        .background(Theme.background)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await container.refresh() }
        .sheet(isPresented: $showCapture) {
            CaptureSheet(startWithVoice: captureWithVoice)
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Greeting.line(for: Date())).font(.title.bold())
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            NavigationLink { SettingsView() } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .padding(10)
                    .background(Circle().fill(Theme.cardBackground))
                    .overlay(Circle().strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
            }
            .accessibilityLabel("Settings")
        }
    }

    private var nowCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Now", systemImage: "clock").font(.headline)
            if container.calendar.authorized {
                if let next = container.calendar.nextUp {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.title).font(.body.weight(.semibold))
                        HStack(spacing: 4) {
                            Text(next.start, style: next.start > Date() ? .relative : .time)
                            if next.start > Date() { Text("to go") }
                            if let loc = next.location, !loc.isEmpty { Text("· \(loc)") }
                        }
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    Text("No classes or events coming up.").foregroundStyle(.secondary)
                }
            } else {
                Button {
                    Task {
                        if await container.calendar.requestAccess() { await container.refresh() }
                    }
                } label: {
                    Label("Connect your calendar", systemImage: "calendar.badge.plus")
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.sky, foreground: Theme.black))
                if let message = container.calendar.connectMessage {
                    Label(message, systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(Theme.orange)
                } else {
                    Text("Your eBwise + Outlook classes are already in the iPhone Calendar — Ninth just reads them.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Divider()
            let due = container.index.dueSoon(within: 7)
            if due.isEmpty {
                Text("Nothing due this week 🎉").foregroundStyle(.secondary)
            } else {
                ForEach(due.prefix(3)) { item in
                    ItemRow(item: item)
                }
                if due.count > 3 {
                    NavigationLink("+\(due.count - 3) more") { DueListView() }.font(.footnote)
                }
            }
        }
        .card()
    }

    private var captureButton: some View {
        Button {
            captureWithVoice = false
            showCapture = true
        } label: {
            Label("Tell Ninth something", systemImage: "plus.bubble.fill")
                .font(.title3.bold())
                .padding(.vertical, 6)
        }
        .buttonStyle(PixelButtonStyle())
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            captureWithVoice = true
            showCapture = true
        })
        .accessibilityHint("Tap to type. Press and hold to talk.")
    }

    private var quickActions: some View {
        HStack(spacing: 10) {
            NavigationLink { InboxView() } label: {
                QuickAction(symbol: "tray", title: "Inbox", badge: container.index.inbox.count)
            }
            NavigationLink { DueListView() } label: {
                QuickAction(symbol: "flag.checkered", title: "Due", badge: container.index.dueSoon(within: 7).count)
            }
            NavigationLink { AskNinthView() } label: {
                QuickAction(symbol: "bubble.left.and.text.bubble.right", title: "Ask", badge: 0)
            }
            NavigationLink { FocusView() } label: {
                QuickAction(symbol: "timer", title: container.focus.running == nil ? "Focus" : "Focusing", badge: 0)
            }
        }
        .buttonStyle(.plain)
    }
}

struct QuickAction: View {
    var symbol: String
    var title: String
    var badge: Int

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3)
            Text(title).font(.caption.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.cardBackground))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
        .overlay(alignment: .topTrailing) {
            if badge > 0 {
                Text("\(badge)")
                    .font(.caption2.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Theme.rose))
                    .offset(x: -4, y: 4)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge)" : title)
    }
}

struct StatChip: View {
    var stat: CreatureStat
    var value: Int

    var body: some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.headline.monospacedDigit())
            Text(stat.label.uppercased()).font(.system(size: 9, weight: .heavy)).tracking(0.5)
                .foregroundStyle(Theme.color(for: stat))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.color(for: stat).opacity(0.15)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.color(for: stat).opacity(0.6), lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stat.label) \(value) XP")
    }
}

/// Segmented, pixel-style progress bar.
struct PixelProgressBar: View {
    var value: Double
    var color: Color
    var segments = 20

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { i in
                Rectangle()
                    .fill(Double(i) < value * Double(segments) ? color : color.opacity(0.18))
            }
        }
        .frame(height: 10)
        .padding(2)
        .overlay(Rectangle().strokeBorder(Theme.outline, lineWidth: 2))
    }
}

struct StatBar: View {
    var label: String
    var value: Int
    var color: Color
    var isPercent = false

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.caption.weight(.semibold)).frame(width: 44, alignment: .leading)
            GeometryReader { geo in
                let fraction = isPercent ? min(1, Double(value) / 100) : Double(value % 100) / 100
                ZStack(alignment: .leading) {
                    Rectangle().fill(color.opacity(0.2))
                    Rectangle().fill(color).frame(width: geo.size.width * fraction)
                }
                .overlay(Rectangle().strokeBorder(Theme.outline, lineWidth: 1.5))
            }
            .frame(height: 10)
            Text(isPercent ? "\(value)%" : "\(value)").font(.caption.monospacedDigit()).frame(width: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(isPercent ? "\(value) percent" : "\(value) XP")")
    }
}

enum Greeting {
    /// Ninth's voice. Malaysia time.
    static func line(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur") ?? .current
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Morning, Nines ☀️"
        case 12..<17: return "Afternoon, Nines"
        case 17..<22: return "Evening, Nines 🌙"
        default: return "Still up, Nines? 👀"
        }
    }
}
