import Foundation
import CoreLocation

/// Exercise from the bundled library (Resources/Data/exercises.json) or custom.
struct Exercise: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var muscle: String
    var secondary: String
    var equipment: String
    var kind: String   // weight | bodyweight | duration | cardio

    var usesWeight: Bool { kind == "weight" }
    var isTimed: Bool { kind == "duration" || kind == "cardio" }

    static func load(bundle: Bundle = .main) -> [Exercise] {
        struct File: Decodable { var exercises: [Exercise] }
        guard let url = bundle.url(forResource: "exercises", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return f.exercises
    }
}

/// A planned exercise inside a routine.
struct RoutineItem: Codable, Hashable, Sendable { var exerciseID: String; var sets: Int; var reps: Int; var restSeconds: Int }

/// Pure training maths (unit-tested).
enum TrainMath {
    // MARK: Strength

    /// Epley estimated one-rep max.
    static func e1RM(weight: Double, reps: Int) -> Double {
        guard reps > 0, weight > 0 else { return 0 }
        return reps == 1 ? weight : weight * (1 + Double(reps) / 30)
    }

    struct SetResult: Equatable, Sendable { var weight: Double; var reps: Int }

    enum PR: String, Equatable, Sendable { case heaviest = "Heaviest weight", e1rm = "Best est. 1RM", volume = "Best set volume", reps = "Most reps" }

    /// Which records this set beats, given the exercise's history.
    static func prs(for set: SetResult, history: [SetResult], bodyweight: Bool) -> [PR] {
        guard !history.isEmpty, set.reps > 0 else { return [] }
        var out: [PR] = []
        if bodyweight {
            if set.reps > (history.map(\.reps).max() ?? 0) { out.append(.reps) }
            return out
        }
        if set.weight > (history.map(\.weight).max() ?? 0) { out.append(.heaviest) }
        if e1RM(weight: set.weight, reps: set.reps) > (history.map { e1RM(weight: $0.weight, reps: $0.reps) }.max() ?? 0) + 0.01 { out.append(.e1rm) }
        if set.weight * Double(set.reps) > (history.map { $0.weight * Double($0.reps) }.max() ?? 0) + 0.01 { out.append(.volume) }
        return out
    }

    /// Progressive overload: hit every target rep last time → add weight; missed badly → same.
    static func suggestion(last: [SetResult], targetReps: Int, equipment: String) -> SetResult? {
        guard let top = last.max(by: { $0.weight < $1.weight }) else { return nil }
        let hitAll = last.allSatisfy { $0.reps >= targetReps }
        let step: Double = switch equipment {
        case "barbell": 2.5
        case "dumbbell": 2
        case "machine", "cable": 2.5
        default: 0
        }
        if hitAll && step > 0 { return SetResult(weight: top.weight + step, reps: targetReps) }
        if hitAll { return SetResult(weight: top.weight, reps: targetReps + 1) }
        return SetResult(weight: top.weight, reps: targetReps)
    }

    /// Plates per side for a barbell (20 kg bar), from the usual Malaysian gym plates.
    static func plates(total: Double, bar: Double = 20) -> [Double] {
        var remaining = max(0, (total - bar) / 2)
        var out: [Double] = []
        for p in [25, 20, 15, 10, 5, 2.5, 1.25] as [Double] {
            while remaining + 0.0001 >= p { out.append(p); remaining -= p }
        }
        return out
    }

    // MARK: Programs (auto-generated routines)

    enum Program: String, CaseIterable, Identifiable, Sendable {
        case ppl = "Push / Pull / Legs", upperLower = "Upper / Lower", fullBody = "Full body ×3", beginner = "Beginner"
        var id: String { rawValue }
    }

    static func routines(for program: Program) -> [(name: String, items: [RoutineItem])] {
        func r(_ id: String, _ sets: Int = 3, _ reps: Int = 10, _ rest: Int = 90) -> RoutineItem { RoutineItem(exerciseID: id, sets: sets, reps: reps, restSeconds: rest) }
        switch program {
        case .ppl:
            return [("Push", [r("bench-press-barbell", 4, 8, 150), r("incline-bench-press-dumbbell", 3, 10), r("shoulder-press-dumbbell", 3, 10), r("lateral-raise-dumbbell", 3, 15, 60), r("tricep-pushdown-cable", 3, 12, 60)]),
                    ("Pull", [r("deadlift-barbell", 3, 5, 180), r("lat-pulldown-cable", 3, 10), r("seated-cable-row", 3, 10), r("face-pull", 3, 15, 60), r("bicep-curl-dumbbell", 3, 12, 60)]),
                    ("Legs", [r("squat-barbell", 4, 6, 180), r("romanian-deadlift-barbell", 3, 10, 120), r("leg-press", 3, 12), r("lying-leg-curl", 3, 12, 60), r("standing-calf-raise", 4, 15, 60)])]
        case .upperLower:
            return [("Upper", [r("bench-press-barbell", 4, 6, 150), r("bent-over-row-barbell", 4, 8, 120), r("shoulder-press-dumbbell", 3, 10), r("lat-pulldown-cable", 3, 10), r("hammer-curl", 2, 12, 60), r("tricep-pushdown-cable", 2, 12, 60)]),
                    ("Lower", [r("squat-barbell", 4, 6, 180), r("romanian-deadlift-barbell", 3, 8, 120), r("bulgarian-split-squat", 3, 10), r("seated-leg-curl", 3, 12, 60), r("standing-calf-raise", 3, 15, 60), r("plank", 3, 45, 60)])]
        case .fullBody:
            return [("Full body A", [r("squat-barbell", 3, 8, 150), r("bench-press-barbell", 3, 8, 120), r("bent-over-row-barbell", 3, 8, 120), r("lateral-raise-dumbbell", 2, 15, 60)]),
                    ("Full body B", [r("deadlift-barbell", 3, 5, 180), r("overhead-press-barbell", 3, 8, 120), r("pull-up", 3, 8, 120), r("hip-thrust-barbell", 3, 10)]),
                    ("Full body C", [r("leg-press", 3, 12), r("incline-bench-press-dumbbell", 3, 10), r("seated-cable-row", 3, 10), r("bicep-curl-dumbbell", 2, 12, 60), r("tricep-pushdown-cable", 2, 12, 60)])]
        case .beginner:
            return [("Beginner A", [r("goblet-squat", 3, 10), r("chest-press-machine", 3, 10), r("lat-pulldown-cable", 3, 10), r("plank", 3, 30, 60)]),
                    ("Beginner B", [r("leg-press", 3, 10), r("shoulder-press-machine", 3, 10), r("seated-cable-row", 3, 10), r("glute-bridge", 3, 12, 60)])]
        }
    }

    /// Next routine in rotation after the last one done.
    static func nextRoutine(names: [String], lastDone: String?) -> String? {
        guard !names.isEmpty else { return nil }
        guard let lastDone, let i = names.firstIndex(of: lastDone) else { return names.first }
        return names[(i + 1) % names.count]
    }

    // MARK: Running

    struct RunPoint: Codable, Hashable, Sendable { var lat: Double; var lon: Double; var alt: Double; var t: Double }

    /// Keeps every n-th point so long routes stay light (first and last always kept).
    static func thin(_ pts: [RunPoint], maxPoints: Int) -> [RunPoint] {
        guard pts.count > maxPoints, maxPoints > 2 else { return pts }
        let step = Double(pts.count - 1) / Double(maxPoints - 1)
        return (0..<maxPoints).map { pts[min(pts.count - 1, Int((Double($0) * step).rounded()))] }
    }

    /// Route split into chunks coloured by speed: 0 = slowest third, 1 = middle, 2 = fastest.
    static func paceSegments(_ pts: [RunPoint], chunk: Int = 8) -> [(coords: [RunPoint], band: Int)] {
        guard pts.count > chunk else { return pts.count > 1 ? [(pts, 1)] : [] }
        var segs: [(coords: [RunPoint], speed: Double)] = []
        var i = 0
        while i < pts.count - 1 {
            let j = min(pts.count - 1, i + chunk)
            let slice = Array(pts[i...j])
            let d = zip(slice, slice.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
            let dt = max(1, slice.last!.t - slice.first!.t)
            segs.append((slice, d / dt))
            i = j
        }
        let sorted = segs.map(\.speed).sorted()
        let lo = sorted[sorted.count / 3], hi = sorted[(sorted.count * 2) / 3]
        return segs.map { ($0.coords, $0.speed < lo ? 0 : ($0.speed > hi ? 2 : 1)) }
    }

    static func distance(_ a: RunPoint, _ b: RunPoint) -> Double {
        CLLocation(latitude: a.lat, longitude: a.lon).distance(from: CLLocation(latitude: b.lat, longitude: b.lon))
    }

    /// Cumulative distance (m) at each point.
    static func cumulative(_ pts: [RunPoint]) -> [Double] {
        var out: [Double] = [0]
        for i in 1..<max(1, pts.count) { out.append(out[i - 1] + distance(pts[i - 1], pts[i])) }
        return Array(out.prefix(pts.count))
    }

    /// Seconds for each full kilometre.
    static func splits(_ pts: [RunPoint]) -> [Double] {
        guard pts.count > 1 else { return [] }
        let cum = cumulative(pts)
        var out: [Double] = []
        var lastT = pts[0].t
        var nextKm = 1000.0
        for i in 1..<pts.count where cum[i] >= nextKm {
            // interpolate the exact crossing time
            let d0 = cum[i - 1], d1 = cum[i]
            let frac = d1 > d0 ? (nextKm - d0) / (d1 - d0) : 1
            let t = pts[i - 1].t + (pts[i].t - pts[i - 1].t) * frac
            out.append(t - lastT)
            lastT = t
            nextKm += 1000
        }
        return out
    }

    /// Fastest time (s) to cover `meters` anywhere in the run (two-pointer window).
    static func bestEffort(_ pts: [RunPoint], meters: Double) -> Double? {
        let cum = cumulative(pts)
        guard let total = cum.last, total >= meters else { return nil }
        var best = Double.infinity
        var j = 0
        for i in 0..<pts.count {
            while j < pts.count && cum[j] - cum[i] < meters { j += 1 }
            if j >= pts.count { break }
            best = min(best, pts[j].t - pts[i].t)
        }
        return best.isFinite ? best : nil
    }

    static func elevationGain(_ pts: [RunPoint]) -> Double {
        var gain = 0.0
        var smoothed: [Double] = []
        for (i, p) in pts.enumerated() {
            let w = pts[max(0, i - 2)...min(pts.count - 1, i + 2)].map(\.alt)
            smoothed.append(w.reduce(0, +) / Double(w.count))
            _ = p
        }
        for i in 1..<max(1, smoothed.count) where smoothed[i] > smoothed[i - 1] { gain += smoothed[i] - smoothed[i - 1] }
        return gain
    }

    static func pace(secondsPerKm: Double) -> String {
        guard secondsPerKm.isFinite, secondsPerKm > 0, secondsPerKm < 3600 else { return "–:––" }
        let s = Int(secondsPerKm.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: CSV import (Hevy / Strong / Lyfta-style exports)

    struct ImportedSet: Equatable, Sendable {
        var workout: String
        var start: Date
        var exercise: String
        var weight: Double
        var reps: Int
        var isWarmup: Bool
    }

    /// Parses Hevy ("title","start_time",…,"exercise_title","set_type","weight_kg","reps") and
    /// Strong ("Date","Workout Name","Exercise Name","Set Order","Weight","Reps") style CSVs.
    static func parseWorkoutCSV(_ text: String) -> [ImportedSet] {
        let rows = csvRows(text)
        guard let header = rows.first?.map({ $0.lowercased().trimmingCharacters(in: .whitespaces) }) else { return [] }
        func col(_ names: [String]) -> Int? { names.lazy.compactMap { header.firstIndex(of: $0) }.first }
        guard let exI = col(["exercise_title", "exercise name", "exercise"]),
              let repsI = col(["reps"]) else { return [] }
        let weightI = col(["weight_kg", "weight (kg)", "weight"])
        let titleI = col(["title", "workout name", "workout"])
        let dateI = col(["start_time", "date", "start time"])
        let typeI = col(["set_type", "set type"])
        let formats = ["d MMM yyyy, HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "dd/MM/yyyy HH:mm", "MM/dd/yyyy HH:mm"]
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = NoteDate.timeZone
        func parseDate(_ s: String) -> Date? {
            for fmt in formats { f.dateFormat = fmt; if let d = f.date(from: s) { return d } }
            return ISO8601DateFormatter().date(from: s)
        }
        return rows.dropFirst().compactMap { r in
            guard r.count > max(exI, repsI), let repsD = Double(r[repsI]), repsD > 0 else { return nil }
            let reps = Int(repsD)
            guard reps > 0 else { return nil }
            let weight = weightI.flatMap { $0 < r.count ? Double(r[$0]) : nil } ?? 0
            return ImportedSet(workout: titleI.map { r[$0] } ?? "Workout",
                               start: dateI.flatMap { $0 < r.count ? parseDate(r[$0]) : nil } ?? Date(timeIntervalSince1970: 0),
                               exercise: r[exI], weight: weight, reps: reps,
                               isWarmup: typeI.map { $0 < r.count && r[$0].lowercased().contains("warm") } ?? false)
        }
    }

    static func csvRows(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        var it = Array(text.replacingOccurrences(of: "\r\n", with: "\n")).makeIterator()
        while let c = it.next() {
            if quoted {
                if c == "\"" {
                    if let n = it.next() {
                        if n == "\"" { field.append("\"") } else { quoted = false; if n == "," { row.append(field); field = "" } else if n == "\n" { row.append(field); rows.append(row); row = []; field = "" } else { field.append(n) } }
                    } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { row.append(field); field = "" }
            else if c == "\n" { row.append(field); rows.append(row); row = []; field = "" }
            else { field.append(c) }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows.filter { !($0.count == 1 && $0[0].isEmpty) }
    }

    /// Best library match for an imported exercise name (case/punctuation-insensitive).
    static func match(_ name: String, in library: [Exercise]) -> Exercise? {
        func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let n = norm(name)
        if let exact = library.first(where: { norm($0.name) == n }) { return exact }
        let words = Set(name.lowercased().split { !$0.isLetter }.map(String.init))
        return library.max { a, b in
            let wa = Set(a.name.lowercased().split { !$0.isLetter }.map(String.init)).intersection(words).count
            let wb = Set(b.name.lowercased().split { !$0.isLetter }.map(String.init)).intersection(words).count
            return wa < wb
        }.flatMap { best in
            Set(best.name.lowercased().split { !$0.isLetter }.map(String.init)).intersection(words).count >= max(1, words.count - 1) ? best : nil
        }
    }
}
