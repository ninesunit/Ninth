import SwiftUI

/// App shell: five tabs, each with its own navigation stack.
struct MainTabView: View {
    @Environment(AppContainer.self) private var container
    @State private var tab: Tab = .home

    enum Tab: Hashable { case home, brain, uni, body, more }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }
                .tabItem { Label("Ninth", systemImage: "sparkles") }
                .tag(Tab.home)
            NavigationStack { BrainView() }
                .tabItem { Label("Brain", systemImage: "brain") }
                .tag(Tab.brain)
                .badge(container.index.inbox.count)
            NavigationStack { UniView() }
                .tabItem { Label("Uni", systemImage: "graduationcap") }
                .tag(Tab.uni)
            NavigationStack { BodyView() }
                .tabItem { Label("Body", systemImage: "figure.run") }
                .tag(Tab.body)
            NavigationStack { MoreView() }
                .tabItem { Label("More", systemImage: "square.grid.2x2") }
                .tag(Tab.more)
        }
        .sensoryFeedback(.selection, trigger: tab)
        .onChange(of: tab) { _, _ in SoundFX.shared.play(.tick) }
    }
}

/// Section header used across screens: small caps label + optional trailing control.
struct SectionHeader<Trailing: View>: View {
    var title: String
    var symbol: String?
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, symbol: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.symbol = symbol
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            if let symbol { Image(systemName: symbol).foregroundStyle(Theme.accent) }
            Text(title.uppercased()).font(.caption.weight(.heavy)).tracking(1.2).foregroundStyle(.secondary)
            Spacer()
            trailing()
        }
        .padding(.top, 6)
    }
}

/// Friendly empty state in Ninth's voice.
struct EmptyState: View {
    var symbol: String
    var title: String
    var message: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(Theme.accent.opacity(0.7))
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

/// Grid tile used on the More screen.
struct Tile: View {
    var symbol: String
    var title: String
    var subtitle: String
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.title2).foregroundStyle(color)
            Text(title).font(.headline)
            Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .card(tint: color)
    }
}

/// Screen background + standard padding for scrollable dashboards.
struct Dashboard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content() }
                .padding()
        }
        .background(Theme.background)
    }
}
