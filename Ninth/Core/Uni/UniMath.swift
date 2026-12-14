import Foundation

/// Pure Uni calculations (CLAUDE.md §16.6: grade/attendance maths are unit-tested).
enum UniMath {
    // MARK: Attendance

    struct AttendanceSummary: Equatable, Sendable {
        var attended: Int
        var held: Int
        var remaining: Int
        var minimum: Double

        var rate: Double { held == 0 ? 1 : Double(attended) / Double(held) }
        /// Classes he can still miss this trimester and stay at/above the minimum.
        var canMiss: Int {
            let total = held + remaining
            let needed = Int((minimum * Double(total)).rounded(.up))
            return max(0, (attended + remaining) - needed)
        }
        var status: Status {
            if held == 0 { return .fine }
            if rate < minimum { return .below }
            return canMiss <= 1 ? .tight : .fine
        }
        enum Status: Equatable { case fine, tight, below }
    }

    static func attendance(attended: Int, held: Int, remaining: Int, minimum: Double) -> AttendanceSummary {
        AttendanceSummary(attended: attended, held: held, remaining: remaining, minimum: minimum)
    }

    // MARK: Grades (MMU-style bands)

    static let gradeBands: [(grade: String, min: Double)] = [
        ("A+", 90), ("A", 80), ("A-", 75), ("B+", 70), ("B", 65), ("B-", 60),
        ("C+", 55), ("C", 50), ("D", 40), ("F", 0),
    ]

    static func grade(for percent: Double) -> String {
        gradeBands.first { percent >= $0.min }?.grade ?? "F"
    }

    static func minimum(for grade: String) -> Double? {
        gradeBands.first { $0.grade == grade }?.min
    }

    struct GradeSummary: Equatable, Sendable {
        /// Percentage points earned so far (out of 100 for the whole subject).
        var earned: Double
        /// Weight already marked.
        var markedWeight: Double
        /// Weight not yet marked.
        var remainingWeight: Double
        /// Average on marked work, 0-100.
        var currentAverage: Double?
        var projectedGrade: String?
    }

    static func summary(_ items: [(weight: Double, score: Double?, max: Double)]) -> GradeSummary {
        var earned = 0.0, marked = 0.0, total = 0.0
        for i in items {
            total += i.weight
            if let s = i.score, i.max > 0 {
                earned += i.weight * min(1, max(0, s / i.max))
                marked += i.weight
            }
        }
        let avg = marked > 0 ? earned / marked * 100 : nil
        return GradeSummary(earned: earned, markedWeight: marked, remainingWeight: max(0, total - marked),
                            currentAverage: avg, projectedGrade: avg.map(grade(for:)))
    }

    /// Score (%) needed on the remaining work to finish at `target` overall.
    /// nil = no remaining work; >100 = out of reach; <=0 = already secured.
    static func neededOnRemaining(_ s: GradeSummary, target: Double) -> Double? {
        guard s.remainingWeight > 0 else { return nil }
        return (target - s.earned) / s.remainingWeight * 100
    }

    // MARK: Spaced repetition (SM-2 lite)

    struct Review: Equatable, Sendable { var interval: Double; var ease: Double; var reps: Int; var due: Date }

    /// quality: 0 = forgot, 1 = hard, 2 = good, 3 = easy.
    static func review(interval: Double, ease: Double, reps: Int, quality: Int, now: Date) -> Review {
        var ease = ease, reps = reps, interval = interval
        if quality == 0 {
            reps = 0
            interval = 0.007   // ~10 minutes
            ease = max(1.3, ease - 0.2)
        } else {
            reps += 1
            switch reps {
            case 1: interval = quality == 1 ? 1 : (quality == 3 ? 3 : 1)
            case 2: interval = quality == 3 ? 7 : 4
            default: interval = interval * ease * (quality == 1 ? 0.6 : (quality == 3 ? 1.3 : 1))
            }
            ease = max(1.3, ease + (quality == 1 ? -0.15 : (quality == 3 ? 0.15 : 0)))
        }
        return Review(interval: interval, ease: ease, reps: reps, due: now.addingTimeInterval(interval * 86_400))
    }

    // MARK: Subjects from calendar titles

    /// Finds a subject code in an event title ("TSE2231 Lecture - CQAR1001").
    static func subjectCode(in title: String) -> String? {
        guard let r = title.range(of: "\\b[A-Z]{3}\\d{4}\\b", options: .regularExpression) else { return nil }
        return String(title[r])
    }

    /// Best guess at the subject's name from an event title.
    static func subjectName(from title: String, code: String) -> String {
        var s = title.replacingOccurrences(of: code, with: "")
        for noise in ["Lecture", "Tutorial", "Lab", "LEC", "TUT", "LAB", "Class", "-", "–", "(", ")", ":"] {
            s = s.replacingOccurrences(of: noise, with: " ")
        }
        s = s.replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? code : s
    }

    /// Exams become "bosses".
    static func isExam(_ title: String) -> Bool {
        let t = title.lowercased()
        return ["exam", "final", "midterm", "mid-term", "test", "quiz"].contains { t.contains($0) }
    }

    /// Boss HP: starts at 100, each prep action deals damage (more for focus minutes).
    static func bossHP(prepCaptures: Int, focusMinutes: Double) -> Int {
        let damage = prepCaptures * 8 + Int(focusMinutes / 5) * 2
        return max(0, 100 - damage)
    }
}
