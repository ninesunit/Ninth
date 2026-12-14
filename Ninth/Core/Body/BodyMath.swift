import Foundation
import HealthKit

/// Pure Body logic (unit-tested). Supportive by design: showing up counts.
enum BodyMath {
    // MARK: XP

    static func xp(for w: WorkoutRecord) -> [CreatureStat: Int] {
        let base = min(40, max(8, Int(w.minutes / 2)))
        let bonus = (w.distanceKm ?? 0) >= 3 ? 10 : 0
        return [.body: base + bonus, .bond: 1]
    }

    /// Step XP for the day: 2 per 1k steps up to 10k, plus a 10k bonus.
    static func stepXP(_ steps: Int) -> Int {
        min(20, steps / 1000 * 2) + (steps >= 10_000 ? 5 : 0)
    }

    // MARK: Readiness

    struct Readiness: Equatable {
        enum Level: String { case rest, light, full }
        var score: Int
        var level: Level
        var reason: String
    }

    static func readiness(lastSleep: Double?, avgSleep: Double?, workoutsLast3Days: Int, restingHR: Double?, avgRestingHR: Double?) -> Readiness {
        var score = 70
        var reasons: [String] = []
        if let s = lastSleep {
            if s < 5 { score -= 25; reasons.append("short sleep (\(String(format: "%.1f", s))h)") }
            else if s < 6.5 { score -= 10; reasons.append("a bit low on sleep") }
            else if s >= 7.5 { score += 10; reasons.append("good sleep") }
            if let avg = avgSleep, s < avg - 1.5 { score -= 5 }
        }
        if workoutsLast3Days >= 3 { score -= 15; reasons.append("3 workouts in 3 days") }
        else if workoutsLast3Days == 0 { score += 10; reasons.append("fresh legs") }
        if let rhr = restingHR, let avg = avgRestingHR, rhr > avg + 5 { score -= 10; reasons.append("resting HR is up") }
        score = min(100, max(0, score))
        let level: Readiness.Level = score < 45 ? .rest : (score < 70 ? .light : .full)
        return Readiness(score: score, level: level, reason: reasons.isEmpty ? "no strong signals today" : reasons.joined(separator: ", "))
    }

    static func mission(for level: Readiness.Level, dayIndex: Int) -> String {
        let options: [String] = switch level {
        case .rest: ["Rest day. A slow 10-minute walk still counts.", "Stretch for 5 minutes and call it a win.", "Sleep early tonight — that's the mission."]
        case .light: ["10-minute walk after dinner.", "Just put on your shoes and do 5 minutes outside.", "15 minutes of easy jogging, walk breaks allowed.", "Take the stairs twice today."]
        case .full: ["Gym session with the boys? Even 30 minutes counts.", "Run-walk: 1 min jog / 1 min walk × 10.", "Leg day. You know it. I know it.", "20-minute jog at chatting pace."]
        }
        return options[abs(dayIndex) % options.count]
    }

    // MARK: Weight (gentle: weekly averages only)

    static func weeklyAverages(_ points: [(day: String, kg: Double)]) -> [(week: String, kg: Double)] {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = NoteDate.timeZone
        var buckets: [String: [Double]] = [:]
        for p in points {
            guard let d = NoteDate.parse(p.day) else { continue }
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
            let key = String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
            buckets[key, default: []].append(p.kg)
        }
        return buckets.map { (week: $0.key, kg: average($0.value) ?? 0) }.sorted { $0.week < $1.week }
    }

    static func average(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    // MARK: Jog window

    struct HourForecast: Sendable, Equatable { var time: Date; var tempC: Double; var rainChance: Int }

    /// Best hour in the next ~16h to jog: not raining, not too hot, not during an event,
    /// daylight-ish (6:00-9:30 or 17:00-20:00 preferred).
    static func bestJogWindow(forecast: [HourForecast], busy: [(Date, Date)], now: Date) -> BodyStore.JogWindow? {
        let cal = ReminderPlanner.calendar
        let candidates = forecast.filter { $0.time > now && $0.time < now.addingTimeInterval(16 * 3600) }
        var best: (HourForecast, Double)?
        for h in candidates {
            let hour = cal.component(.hour, from: h.time)
            guard (6...20).contains(hour) else { continue }
            let end = h.time.addingTimeInterval(45 * 60)
            if busy.contains(where: { $0.0 < end && $0.1 > h.time }) { continue }
            var score = 100.0
            score -= Double(h.rainChance)
            score -= max(0, h.tempC - 28) * 8
            if (6...9).contains(hour) || (17...19).contains(hour) { score += 20 }
            if best == nil || score > best!.1 { best = (h, score) }
        }
        guard let (h, score) = best, score > 30 else { return nil }
        let reason = h.rainChance < 20 ? "dry and \(Int(h.tempC))°C" : "\(h.rainChance)% rain, \(Int(h.tempC))°C"
        return .init(start: h.time, tempC: h.tempC, rainChance: h.rainChance, reason: reason)
    }

    // MARK: Names

    static func name(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: "Run"
        case .walking: "Walk"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .cycling: "Ride"
        case .swimming: "Swim"
        case .hiking: "Hike"
        case .highIntensityIntervalTraining: "HIIT"
        case .yoga: "Yoga"
        case .badminton: "Badminton"
        case .basketball: "Basketball"
        case .soccer: "Football"
        case .coreTraining: "Core"
        case .dance: "Dance"
        default: "Workout"
        }
    }
}

/// Free weather (Open-Meteo, no key) — the one optional network call besides the model
/// download (CLAUDE.md §12). Kuala Lumpur / Cyberjaya by default, cached for an hour.
enum Weather {
    nonisolated(unsafe) private static var cache: (Date, [BodyMath.HourForecast])?
    private static let lock = NSLock()

    static var latitude: Double { UserDefaults.standard.object(forKey: "weather.lat") as? Double ?? 2.9276 }   // MMU Cyberjaya
    static var longitude: Double { UserDefaults.standard.object(forKey: "weather.lon") as? Double ?? 101.6416 }

    static func hourly() async -> [BodyMath.HourForecast]? {
        if let cached = cached() { return cached }
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            .init(name: "latitude", value: String(latitude)), .init(name: "longitude", value: String(longitude)),
            .init(name: "hourly", value: "temperature_2m,precipitation_probability"),
            .init(name: "timezone", value: "Asia/Kuala_Lumpur"), .init(name: "forecast_days", value: "2"),
        ]
        do {
            let (data, _) = try await URLSession.shared.data(from: comps.url!)
            let parsed = parse(data)
            if let parsed { store(parsed) }
            return parsed
        } catch {
            Log.warning("Weather unavailable: \(error.localizedDescription)", category: "weather")
            return nil
        }
    }

    private static func cached() -> [BodyMath.HourForecast]? {
        lock.lock(); defer { lock.unlock() }
        guard let c = cache, Date().timeIntervalSince(c.0) < 3600 else { return nil }
        return c.1
    }

    private static func store(_ f: [BodyMath.HourForecast]) {
        lock.lock(); defer { lock.unlock() }
        cache = (Date(), f)
    }

    static func parse(_ data: Data) -> [BodyMath.HourForecast]? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hourly = obj["hourly"] as? [String: Any],
              let times = hourly["time"] as? [String],
              let temps = hourly["temperature_2m"] as? [Double] else { return nil }
        let rain = hourly["precipitation_probability"] as? [Int] ?? []
        return times.enumerated().compactMap { i, t in
            guard let d = NoteDate.parse(t), i < temps.count else { return nil }
            return .init(time: d, tempC: temps[i], rainChance: i < rain.count ? rain[i] : 0)
        }
    }

    /// Current conditions for moods ("rainy", "hot").
    static func now() async -> BodyMath.HourForecast? {
        guard let f = await hourly() else { return nil }
        return f.min { abs($0.time.timeIntervalSinceNow) < abs($1.time.timeIntervalSinceNow) }
    }
}
