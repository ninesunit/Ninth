import Foundation
import SwiftUI
import UIKit

/// Body outline + muscle shapes (MIT art from react-native-body-highlighter, recoloured in Nyx's palette).
struct Anatomy: @unchecked Sendable {
    struct Part: Codable, Sendable { var slug: String; var paths: [String] }
    struct File: Codable, Sendable { var front: [Part]; var back: [Part]; var frontBox: [Double]; var backBox: [Double] }

    let front: [(slug: String, path: Path)]
    let back: [(slug: String, path: Path)]
    let frontBox: CGRect
    let backBox: CGRect

    static let shared: Anatomy = load()

    static func load(bundle: Bundle = .main) -> Anatomy {
        guard let url = bundle.url(forResource: "anatomy", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else {
            return Anatomy(front: [], back: [], frontBox: .zero, backBox: .zero)
        }
        func build(_ parts: [Part]) -> [(slug: String, path: Path)] {
            parts.flatMap { p in p.paths.map { (slug: p.slug, path: SVGPath.parse($0)) } }
        }
        func box(_ b: [Double]) -> CGRect { b.count == 4 ? CGRect(x: b[0], y: b[1], width: b[2], height: b[3]) : .zero }
        return Anatomy(front: build(f.front), back: build(f.back), frontBox: box(f.frontBox), backBox: box(f.backBox))
    }
}

/// Step-by-step guide per exercise (photos + instructions from free-exercise-db, public domain).
struct ExerciseGuide: Codable, Sendable {
    var source: String
    var level: String?
    var mechanic: String?
    var force: String?
    var instructions: [String]
    var primary: [String]
    var secondary: [String]
    var images: Int

    struct File: Codable, Sendable { var credit: String; var guides: [String: ExerciseGuide] }

    static let all: [String: ExerciseGuide] = {
        guard let url = Bundle.main.url(forResource: "exercise_guides", withExtension: "json"),
              let d = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: d) else { return [:] }
        return f.guides
    }()

    static func imageName(_ exerciseID: String, _ frame: Int) -> String { "guide-\(exerciseID)-\(frame).jpg" }

    static func image(_ exerciseID: String, _ frame: Int) -> UIImage? {
        guard let url = Bundle.main.url(forResource: "guide-\(exerciseID)-\(frame)", withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

/// Muscle groups, recovery and weekly load (pure, unit-tested).
enum MuscleMath {
    struct Group: Identifiable, Hashable, Sendable {
        var id: String
        var name: String
        var section: String          // Push / Pull / Legs / Core
        var slugs: [String]
        var recoveryHours: Double
    }

    static let groups: [Group] = [
        Group(id: "chest", name: "Chest", section: "Push", slugs: ["chest"], recoveryHours: 48),
        Group(id: "shoulders", name: "Shoulders", section: "Push", slugs: ["deltoids"], recoveryHours: 40),
        Group(id: "triceps", name: "Triceps", section: "Push", slugs: ["triceps"], recoveryHours: 36),
        Group(id: "back", name: "Back", section: "Pull", slugs: ["upper-back", "lower-back"], recoveryHours: 48),
        Group(id: "biceps", name: "Biceps", section: "Pull", slugs: ["biceps"], recoveryHours: 36),
        Group(id: "traps", name: "Traps", section: "Pull", slugs: ["trapezius"], recoveryHours: 36),
        Group(id: "forearms", name: "Forearms", section: "Pull", slugs: ["forearm"], recoveryHours: 30),
        Group(id: "quads", name: "Quads", section: "Legs", slugs: ["quadriceps"], recoveryHours: 56),
        Group(id: "hamstrings", name: "Hamstrings", section: "Legs", slugs: ["hamstring"], recoveryHours: 56),
        Group(id: "glutes", name: "Glutes", section: "Legs", slugs: ["gluteal", "adductors"], recoveryHours: 48),
        Group(id: "calves", name: "Calves", section: "Legs", slugs: ["calves", "tibialis"], recoveryHours: 30),
        Group(id: "core", name: "Abs", section: "Core", slugs: ["abs", "obliques"], recoveryHours: 30),
    ]

    /// Our exercise library's muscle words → anatomy slugs (used when an exercise has no guide).
    static func slugs(forMuscle m: String) -> [String] {
        switch m.lowercased() {
        case "chest": ["chest"]
        case "back": ["upper-back", "lower-back"]
        case "shoulders": ["deltoids"]
        case "triceps": ["triceps"]
        case "biceps": ["biceps"]
        case "forearms": ["forearm"]
        case "traps": ["trapezius"]
        case "quads": ["quadriceps"]
        case "hamstrings": ["hamstring"]
        case "glutes": ["gluteal"]
        case "calves": ["calves"]
        case "core": ["abs", "obliques"]
        case "full body": ["quadriceps", "gluteal", "upper-back", "deltoids", "abs"]
        default: []
        }
    }

    /// Primary + secondary slugs for an exercise.
    static func targets(_ ex: Exercise?, guide: ExerciseGuide?) -> (primary: [String], secondary: [String]) {
        if let g = guide, !g.primary.isEmpty { return (g.primary, g.secondary.filter { !g.primary.contains($0) }) }
        guard let ex else { return ([], []) }
        let p = slugs(forMuscle: ex.muscle)
        let s = ex.secondary.split(separator: ",").flatMap { slugs(forMuscle: String($0)) }.filter { !p.contains($0) }
        return (p, s)
    }

    struct WorkSet: Sendable { var at: Date; var primary: [String]; var secondary: [String] }

    /// Recovery 0...100 per group. Each working set adds fatigue (1 primary, 0.5 secondary) that fades
    /// linearly over the group's recovery time. ~8 hard sets = fully worked.
    static func recovery(_ sets: [WorkSet], now: Date = Date()) -> [String: Double] {
        var out: [String: Double] = [:]
        for g in groups {
            var fatigue = 0.0
            for s in sets {
                let w = s.primary.contains(where: g.slugs.contains) ? 1.0 : (s.secondary.contains(where: g.slugs.contains) ? 0.5 : 0)
                guard w > 0 else { continue }
                let h = now.timeIntervalSince(s.at) / 3600
                guard h >= 0 else { continue }
                fatigue += w * max(0, 1 - h / g.recoveryHours)
            }
            out[g.id] = max(0, min(100, 100 - fatigue * 12))
        }
        return out
    }

    static func lastTrained(_ sets: [WorkSet], group: Group) -> Date? {
        sets.filter { $0.primary.contains(where: group.slugs.contains) }.map(\.at).max()
    }

    /// Working sets per anatomy slug (for the "this week" heat map).
    static func load(_ sets: [WorkSet]) -> [String: Double] {
        var out: [String: Double] = [:]
        for s in sets {
            for p in s.primary { out[p, default: 0] += 1 }
            for p in s.secondary { out[p, default: 0] += 0.5 }
        }
        return out
    }

    static func overall(_ rec: [String: Double]) -> Double {
        rec.isEmpty ? 100 : rec.values.reduce(0, +) / Double(rec.count)
    }

    /// Recovery colour: red (worked) → orange → green (ready).
    static func color(_ pct: Double) -> Color {
        pct >= 85 ? Theme.green : (pct >= 55 ? Theme.gold : (pct >= 30 ? Theme.orange : Theme.rose))
    }

    /// Rough minutes for a routine: 40 s per set + rest.
    static func estimatedMinutes(_ items: [RoutineItem]) -> Int {
        Int(items.reduce(0.0) { $0 + Double($1.sets) * (40 + Double($1.restSeconds)) } / 60)
    }
}
