import SwiftUI
import WidgetKit

@main
struct NinthApp: App {
    @State private var container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        CrashBreadcrumbs.shared.start()
        Log.notice("Launch \(BuildInfo.current.display) on \(BuildInfo.current.deviceName) \(BuildInfo.current.systemVersion)", category: "app")
        _container = State(initialValue: AppContainer())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(container)
                .tint(Theme.accent)
                .fontDesign(.rounded)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                CrashBreadcrumbs.shared.markActive()
                SharedStore.defaults?.set(Date(), forKey: SharedStore.Key.lastAppOpen)
                WidgetCenter.shared.reloadAllTimelines()
            case .background:
                CrashBreadcrumbs.shared.markBackground()
                Log.info("Went to background. \(MemorySnapshot.current().summary)", category: "app")
            default:
                break
            }
        }
    }
}

struct RootView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.scenePhase) private var scenePhase
    @State private var showProbe = false

    var body: some View {
        Group {
            if container.creature.hasStarter {
                NavigationStack { HomeView() }
            } else {
                StarterPickerView()
            }
        }
        .sheet(isPresented: $showProbe) {
            NavigationStack { ProbeView(isFirstRunOfBuild: true) }
        }
        .fullScreenCover(item: Binding(
            get: { container.creature.pendingEvolution.map { EvolutionItem(evolution: $0) } },
            set: { if $0 == nil { container.creature.pendingEvolution = nil } }
        )) { item in
            EvolutionView(evolution: item.evolution)
        }
        .task {
            await container.refresh()
            if container.flags.isOn(.autoProbeOnNewBuild) && container.probe.isNewBuild {
                await container.probe.run(modelManager: container.models)
                showProbe = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await container.refresh() } }
            if phase == .background { Task { await container.scheduleBriefing() } }
        }
    }
}

struct EvolutionItem: Identifiable {
    var evolution: CreatureState.Evolution
    var id: Date { evolution.date }
}
