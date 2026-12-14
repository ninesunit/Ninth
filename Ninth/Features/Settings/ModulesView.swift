import SwiftUI

extension AppModule {
    /// The screen for each module.
    @MainActor @ViewBuilder
    var destination: some View {
        switch self {
        case .brain: BrainView()
        case .uni: UniView()
        case .train: TrainView()
        case .eat: FoodView()
        case .money: MoneyView()
        case .focus: FocusView()
        case .music: MusicCornerView()
        case .games: GamesView()
        case .pranks: PrankKitView()
        case .recaps: RecapsView()
        case .evolve: EvolveView()
        case .places: PlacesRemindersView()
        }
    }

    var color: Color {
        switch self {
        case .brain: Theme.purple
        case .uni: Theme.blue
        case .train: Theme.green
        case .eat: Theme.orange
        case .money: Theme.gold
        case .focus: Theme.mind
        case .music: Theme.pink
        case .games: Theme.spark
        case .pranks: Theme.purple
        case .recaps: Theme.sky
        case .evolve: Theme.grape
        case .places: Theme.green
        }
    }
}

/// Make Ninth yours: which modules are tabs, which are hidden, what Home shows and in what order.
struct ModulesView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        let m = container.modules
        List {
            Section {
                ForEach(m.tabs) { mod in
                    Label(mod.title, systemImage: mod.symbol)
                }
                .onMove { m.moveTabs(from: $0, to: $1) }
                .onDelete { idx in for i in idx { m.setTab(m.tabs[i], false) } }
            } header: {
                Text("Tabs (up to \(ModuleLayout.maxTabs), between Ninth and More)")
            } footer: {
                Text("Drag to reorder, swipe to remove. Add more below.")
            }
            Section("Modules") {
                ForEach(AppModule.allCases) { mod in
                    HStack {
                        Label(mod.title, systemImage: mod.symbol).foregroundStyle(m.isOn(mod) ? .primary : .secondary)
                        Spacer()
                        if m.isOn(mod) {
                            Button(m.tabs.contains(mod) ? "Tab ✓" : "Make tab") { m.setTab(mod, !m.tabs.contains(mod)) }
                                .font(.caption.weight(.bold))
                                .buttonStyle(.bordered)
                                .disabled(!m.tabs.contains(mod) && m.tabs.count >= ModuleLayout.maxTabs)
                        }
                        Toggle("", isOn: Binding(get: { m.isOn(mod) }, set: { m.setVisible(mod, $0) }))
                            .labelsHidden()
                            .disabled(!mod.canHide)
                    }
                }
            }
            Section {
                ForEach(ModuleLayout.home(m.homeOrder, hidden: [])) { card in
                    Toggle(card.title, isOn: Binding(get: { !m.hiddenHome.contains(card) }, set: { m.setHomeCard(card, $0) }))
                }
                .onMove { m.moveHome(from: $0, to: $1) }
            } header: {
                Text("Home cards")
            } footer: {
                Text("Hidden modules keep their data — turn them back on any time. Want a brand-new module? Ask Claude for it as an add-on; it installs from the add-on store without reinstalling.")
            }
            Section { Button("Reset to default", role: .destructive) { m.reset() } }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Customize")
    }
}

/// Add-on store: browse + install from the repo; installed ones update themselves.
struct AddonStoreSection: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        let lib = container.library
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Add-on store", systemImage: "bag.fill").font(.headline)
                Spacer()
                Toggle("Auto-update", isOn: Binding(get: { lib.autoUpdate }, set: { lib.autoUpdate = $0 }))
                    .toggleStyle(.button).font(.caption.weight(.bold))
            }
            if lib.entries.isEmpty {
                Text(lib.status ?? "Loading…").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(lib.entries) { e in
                let installed = lib.installedVersion(e.id)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(e.name) · \(e.version)").font(.subheadline.weight(.semibold))
                        Text(e.description).font(.caption).foregroundStyle(.secondary)
                        Text("Can: " + e.permissions.compactMap { AddonManifest.knownPermissions[$0] }.joined(separator: "; "))
                            .font(.system(size: 10)).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    if let installed, !AddonLibraryMath.isNewer(e.version, than: installed) {
                        Text("Installed").font(.caption.weight(.bold)).foregroundStyle(Theme.green)
                    } else {
                        Button(installed == nil ? "Get" : "Update") { Task { await lib.install(e); SoundFX.shared.play(.success) } }
                            .buttonStyle(PixelButtonStyle(fill: Theme.grape))
                            .disabled(lib.busy)
                    }
                }
            }
            if let s = lib.status, !lib.entries.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary) }
        }
        .card(tint: Theme.grape)
        .task { await lib.fetchIndex() }
    }
}
