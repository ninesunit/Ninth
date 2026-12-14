import SwiftUI
import WidgetKit

/// Phase 0 widget: proves the extension installs, and (via the App Group) whether
/// it can see Ninth's data. Becomes "creature + next class / deadline" in Phase 2.
struct HelloEntry: TimelineEntry {
    let date: Date
    let appGroupAvailable: Bool
    let lastAppOpen: Date?
    let probeSummary: String?
    var creatureName: String? = nil
    var nextUp: String? = nil
}

struct HelloProvider: TimelineProvider {
    func placeholder(in context: Context) -> HelloEntry {
        HelloEntry(date: Date(), appGroupAvailable: true, lastAppOpen: Date(), probeSummary: "12 ok · 2 heads-up · 0 blocked")
    }

    func getSnapshot(in context: Context, completion: @escaping (HelloEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HelloEntry>) -> Void) {
        let entry = makeEntry()
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
    }

    private func makeEntry() -> HelloEntry {
        let defaults = SharedStore.defaults
        defaults?.set(Date(), forKey: SharedStore.Key.lastWidgetRender)
        return HelloEntry(
            date: Date(),
            appGroupAvailable: defaults != nil,
            lastAppOpen: defaults?.object(forKey: SharedStore.Key.lastAppOpen) as? Date,
            probeSummary: defaults?.string(forKey: SharedStore.Key.probeSummary),
            creatureName: defaults?.string(forKey: SharedStore.Key.creatureName),
            nextUp: defaults?.string(forKey: SharedStore.Key.nextUp)
        )
    }
}

struct HelloWidgetView: View {
    var entry: HelloEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "oval.portrait.fill")
                    .foregroundStyle(LinearGradient(colors: [.blue, .green, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(entry.creatureName ?? "Ninth").font(.headline).lineLimit(1)
            }
            if let next = entry.nextUp {
                Text(next).font(.subheadline.weight(.semibold)).lineLimit(family == .systemSmall ? 3 : 2)
            } else {
                Text(entry.creatureName == nil ? "Still an egg 🥚" : "Nothing coming up")
                    .font(.subheadline)
            }
            Spacer(minLength: 0)
            if entry.appGroupAvailable {
                if let open = entry.lastAppOpen {
                    Text("Seen you \(open, style: .relative) ago")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if family != .systemSmall, let summary = entry.probeSummary {
                    Text(summary).font(.caption2).foregroundStyle(.secondary)
                }
            } else {
                Text("No App Group — can't read Ninth's data")
                    .font(.caption2).foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct NinthHelloWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NinthHello", provider: HelloProvider()) { entry in
            HelloWidgetView(entry: entry)
        }
        .configurationDisplayName("Ninth")
        .description("Your Ninth, on the home screen.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
