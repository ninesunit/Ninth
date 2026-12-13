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
    @State private var showProbe = false

    var body: some View {
        NavigationStack {
            HomeView()
        }
        .sheet(isPresented: $showProbe) {
            NavigationStack { ProbeView(isFirstRunOfBuild: true) }
        }
        .task {
            if container.flags.isOn(.autoProbeOnNewBuild) && container.probe.isNewBuild {
                await container.probe.run(modelManager: container.models)
                showProbe = true
            }
        }
    }
}
