import SwiftUI
import WidgetKit

@main
struct NinthApp: App {
    @State private var container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        CrashBreadcrumbs.shared.start()
        Log.notice("Launch \(BuildInfo.current.display) on \(BuildInfo.current.deviceName) \(BuildInfo.current.systemVersion)", category: "app")
        _container = State(initialValue: AppContainer.shared)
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

struct LevelUpItem: Identifiable {
    var level: Int
    var id: Int { level }
}

struct RootView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.scenePhase) private var scenePhase
    @State private var showProbe = false
    @State private var locked = false

    var body: some View {
        Group {
            if container.creature.hasStarter {
                MainTabView()
            } else {
                HeroCreatorView()
            }
        }
        .overlay {
            if locked {
                LockScreen { locked = false }
            }
        }
        .sheet(isPresented: $showProbe) {
            NavigationStack { ProbeView(isFirstRunOfBuild: true) }
        }
        .fullScreenCover(item: Binding(
            get: { container.creature.pendingLevelUp.map { LevelUpItem(level: $0) } },
            set: { if $0 == nil { container.creature.pendingLevelUp = nil } }
        )) { item in
            LevelUpView(level: item.level)
        }
        .task {
            locked = container.flags.isOn(.appLock) && !DemoData.isEnabled
            await DemoData.seed(container)
            await container.refresh(force: true)
            if container.flags.isOn(.autoProbeOnNewBuild) && container.probe.isNewBuild && !DemoData.isEnabled {
                await container.probe.run(modelManager: container.models)
                showProbe = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await container.refresh() } }
            if phase == .background {
                if container.flags.isOn(.appLock) { locked = true }
                Task { await container.didEnterBackground() }
            }
        }
    }
}

/// Face ID app lock (optional, Settings › Privacy).
struct LockScreen: View {
    var unlocked: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.system(size: 44))
            Text("Ninth is locked").font(.title2.bold())
            Button("Unlock") { Task { if await PrivacyLock.authenticate(reason: "Unlock Ninth") { unlocked() } } }
                .buttonStyle(PixelButtonStyle())
                .frame(width: 200)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThickMaterial)
        .task { if await PrivacyLock.authenticate(reason: "Unlock Ninth") { unlocked() } }
    }
}

struct EvolutionItem: Identifiable {
    var evolution: CreatureState.Evolution
    var id: Date { evolution.date }
}
