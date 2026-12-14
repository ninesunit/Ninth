import Foundation
import Observation
import SwiftUI

/// Every feature is a module: show it as a tab, keep it under More, or hide it entirely.
enum AppModule: String, CaseIterable, Identifiable, Codable, Sendable {
    case brain, uni, train, eat, money, focus, music, games, pranks, recaps, evolve, places

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brain: "Brain"
        case .uni: "Uni"
        case .train: "Train"
        case .eat: "Eat"
        case .money: "Money"
        case .focus: "Focus"
        case .music: "Music"
        case .games: "Games"
        case .pranks: "Prank kit"
        case .recaps: "Recaps"
        case .evolve: "Rules & add-ons"
        case .places: "Place reminders"
        }
    }

    var symbol: String {
        switch self {
        case .brain: "brain"
        case .uni: "graduationcap"
        case .train: "dumbbell"
        case .eat: "fork.knife"
        case .money: "creditcard"
        case .focus: "timer"
        case .music: "guitars"
        case .games: "gamecontroller"
        case .pranks: "theatermasks"
        case .recaps: "sparkles.rectangle.stack"
        case .evolve: "wand.and.stars"
        case .places: "location"
        }
    }

    var subtitle: String {
        switch self {
        case .brain: "Search, ask, inbox"
        case .uni: "Timetable, deadlines, grades"
        case .train: "Gym, runs, Health"
        case .eat: "Food near you, auto-logged"
        case .money: "Safe to spend"
        case .focus: "Study timer"
        case .music: "Riffs, hums, lyrics"
        case .games: "Mini-games starring you"
        case .pranks: "Harmless, local, Vexel-approved"
        case .recaps: "Month + season stories"
        case .evolve: "Rules, add-on store"
        case .places: "“When I get home…”"
        }
    }

    /// Settings-level modules that can't be hidden (they hold data you'd lose track of).
    var canHide: Bool { self != .evolve }
}

enum HomeCard: String, CaseIterable, Identifiable, Codable, Sendable {
    case hero, now, quests, capture, actions

    var id: String { rawValue }
    var title: String {
        switch self {
        case .hero: "Hero"
        case .now: "Now (next class, deadlines)"
        case .quests: "Quests"
        case .capture: "Capture button"
        case .actions: "Quick actions"
        }
    }
}

/// Pure layout rules (unit-tested).
enum ModuleLayout {
    static let maxTabs = 3
    static let defaultTabs: [AppModule] = [.brain, .uni, .train]
    static let defaultHome: [HomeCard] = [.hero, .now, .quests, .capture, .actions]

    /// Valid, de-duplicated tabs; hidden modules can't be tabs.
    static func tabs(_ raw: [AppModule], hidden: Set<AppModule>) -> [AppModule] {
        var out: [AppModule] = []
        for m in raw where !hidden.contains(m) && !out.contains(m) { out.append(m) }
        return Array(out.prefix(maxTabs))
    }

    /// What lives under More: everything not a tab and not hidden, in catalogue order.
    static func more(tabs: [AppModule], hidden: Set<AppModule>) -> [AppModule] {
        AppModule.allCases.filter { !tabs.contains($0) && !hidden.contains($0) }
    }

    /// Saved order + any cards added in later versions (appended, so updates never lose cards).
    static func home(_ raw: [HomeCard], hidden: Set<HomeCard>) -> [HomeCard] {
        var out: [HomeCard] = []
        for c in raw + HomeCard.allCases where !out.contains(c) { out.append(c) }
        return out.filter { !hidden.contains($0) }
    }
}

@MainActor
@Observable
final class ModuleStore {
    private(set) var tabs: [AppModule]
    private(set) var hidden: Set<AppModule>
    private(set) var homeOrder: [HomeCard]
    private(set) var hiddenHome: Set<HomeCard>

    init() {
        let d = UserDefaults.standard
        func decode<T: Decodable>(_ key: String) -> T? { d.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        hidden = decode("modules.hidden") ?? [.games]
        tabs = ModuleLayout.tabs(decode("modules.tabs") ?? ModuleLayout.defaultTabs, hidden: decode("modules.hidden") ?? [.games])
        homeOrder = decode("modules.home") ?? ModuleLayout.defaultHome
        hiddenHome = decode("modules.homeHidden") ?? []
    }

    var moreModules: [AppModule] { ModuleLayout.more(tabs: tabs, hidden: hidden) }
    var homeCards: [HomeCard] { ModuleLayout.home(homeOrder, hidden: hiddenHome) }
    func isOn(_ m: AppModule) -> Bool { !hidden.contains(m) }

    func setTab(_ m: AppModule, _ on: Bool) {
        if on { tabs = ModuleLayout.tabs(tabs + [m], hidden: hidden) } else { tabs.removeAll { $0 == m } }
        save()
    }

    func moveTabs(from: IndexSet, to: Int) { tabs.move(fromOffsets: from, toOffset: to); save() }

    func setVisible(_ m: AppModule, _ on: Bool) {
        guard m.canHide || on else { return }
        if on { hidden.remove(m) } else { hidden.insert(m); tabs.removeAll { $0 == m } }
        save()
    }

    func moveHome(from: IndexSet, to: Int) {
        var all = ModuleLayout.home(homeOrder, hidden: [])
        all.move(fromOffsets: from, toOffset: to)
        homeOrder = all
        save()
    }

    func setHomeCard(_ c: HomeCard, _ on: Bool) {
        if on { hiddenHome.remove(c) } else { hiddenHome.insert(c) }
        save()
    }

    func reset() {
        tabs = ModuleLayout.defaultTabs; hidden = [.games]; homeOrder = ModuleLayout.defaultHome; hiddenHome = []
        save()
    }

    private func save() {
        let d = UserDefaults.standard
        let e = JSONEncoder()
        d.set(try? e.encode(tabs), forKey: "modules.tabs")
        d.set(try? e.encode(hidden), forKey: "modules.hidden")
        d.set(try? e.encode(homeOrder), forKey: "modules.home")
        d.set(try? e.encode(hiddenHome), forKey: "modules.homeHidden")
    }
}
