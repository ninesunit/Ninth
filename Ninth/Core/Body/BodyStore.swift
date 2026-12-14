import Foundation
import Observation
import HealthKit
import GRDB

/// Body (CLAUDE.md §7.5): Apple Health import (Lyfta + Strava write into Health), Body XP,
/// readiness, tiny missions, jog windows, gentle weekly weight trend. Never shames.
@MainActor
@Observable
final class BodyStore {
    private(set) var authorized = UserDefaults.standard.bool(forKey: "body.healthAsked")
    private(set) var days: [HealthDay] = []
    private(set) var workouts: [WorkoutRecord] = []
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    private(set) var jogWindow: JogWindow?

    /// Weight is hidden by default (CLAUDE.md §1.5).
    var showWeight: Bool {
        didSet { UserDefaults.standard.set(showWeight, forKey: "body.showWeight") }
    }

    private let health = HKHealthStore()
    private let db: AppDatabase
    private let creature: CreatureStore
    private let calendar: CalendarService
    private let flags: FeatureFlags

    init(db: AppDatabase, creature: CreatureStore, calendar: CalendarService, flags: FeatureFlags) {
        self.db = db
        self.creature = creature
        self.calendar = calendar
        self.flags = flags
        self.showWeight = UserDefaults.standard.bool(forKey: "body.showWeight")
    }

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        var s: Set<HKObjectType> = [HKObjectType.workoutType(), HKSeriesType.workoutRoute()]
        for id in [HKQuantityTypeIdentifier.stepCount, .activeEnergyBurned, .restingHeartRate, .bodyMass, .distanceWalkingRunning] {
            s.insert(HKQuantityType(id))
        }
        s.insert(HKCategoryType(.sleepAnalysis))
        return s
    }

    // MARK: Permission + sync

    func connect() async {
        guard Self.isAvailable, flags.isOn(.healthProbe) else { lastError = "Apple Health isn't available."; return }
        do {
            try await health.requestAuthorization(toShare: [], read: readTypes)
            authorized = true
            UserDefaults.standard.set(true, forKey: "body.healthAsked")
            Log.notice("Health permission requested", category: "body")
            await sync()
        } catch {
            lastError = "Couldn't connect to Health: \(error.localizedDescription)"
            Log.error("Health auth failed: \(error)", category: "body")
        }
    }

    /// Pulls the last 30 days of daily stats + workouts, awards Body XP for new workouts and
    /// step milestones.
    func sync() async {
        guard authorized, Self.isAvailable else { await reload(); return }
        let cal = ReminderPlanner.calendar
        let end = Date()
        let start = cal.date(byAdding: .day, value: -30, to: cal.startOfDay(for: end)) ?? end
        do {
            async let steps = dailySum(.stepCount, unit: .count(), from: start, to: end)
            async let energy = dailySum(.activeEnergyBurned, unit: .kilocalorie(), from: start, to: end)
            async let rhr = dailyAverage(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), from: start, to: end)
            async let weight = dailyAverage(.bodyMass, unit: .gramUnit(with: .kilo), from: start, to: end)
            async let sleep = sleepHours(from: start, to: end)
            async let w = fetchWorkouts(from: start)
            let (s, e, r, wt, sl, wk) = try await (steps, energy, rhr, weight, sleep, w)

            var merged: [String: HealthDay] = [:]
            func day(_ k: String) -> HealthDay { merged[k] ?? HealthDay(day: k) }
            for (k, v) in s { var d = day(k); d.steps = Int(v); merged[k] = d }
            for (k, v) in e { var d = day(k); d.activeEnergy = v; merged[k] = d }
            for (k, v) in r { var d = day(k); d.restingHR = v; merged[k] = d }
            for (k, v) in wt { var d = day(k); d.weightKg = v; merged[k] = d }
            for (k, v) in sl { var d = day(k); d.sleepHours = v; merged[k] = d }
            let healthDays = Array(merged.values)

            let newWorkouts: [WorkoutRecord] = try await db.writer.write { db in
                for d in healthDays { try d.save(db) }
                var fresh: [WorkoutRecord] = []
                for var w in wk {
                    if let existing = try WorkoutRecord.fetchOne(db, key: w.uuid) {
                        w.xpAwarded = existing.xpAwarded
                    }
                    if !w.xpAwarded { fresh.append(w); w.xpAwarded = true }
                    try w.save(db)
                }
                return fresh
            }
            for w in newWorkouts {
                creature.award(BodyMath.xp(for: w), reason: "workout \(w.kind)")
            }
            await awardStepMilestone(days: healthDays)
            lastSync = Date()
            lastError = nil
            Log.info("Health sync: \(healthDays.count) days, \(wk.count) workouts (\(newWorkouts.count) new)", category: "body")
        } catch {
            lastError = "Health sync failed: \(error.localizedDescription)"
            Log.error("Health sync failed: \(error)", category: "body")
        }
        await reload()
        await refreshJogWindow()
    }

    func reload() async {
        authorized = UserDefaults.standard.bool(forKey: "body.healthAsked")
        do {
            let (d, w) = try await db.reader.read { db in
                (try HealthDay.order(Column("day").desc).limit(60).fetchAll(db),
                 try WorkoutRecord.order(Column("start").desc).limit(50).fetchAll(db))
            }
            days = d
            workouts = w
        } catch {
            Log.error("Body reload failed: \(error)", category: "body")
        }
    }

    private func awardStepMilestone(days: [HealthDay]) async {
        let today = NoteDate.format(Date(), includeTime: false)
        guard let steps = days.first(where: { $0.day == today })?.steps else { return }
        let key = "body.stepXP.\(today)"
        let already = UserDefaults.standard.integer(forKey: key)
        let earned = BodyMath.stepXP(steps)
        if earned > already {
            creature.award([.body: earned - already], reason: "\(steps) steps")
            UserDefaults.standard.set(earned, forKey: key)
        }
    }

    // MARK: Derived

    var today: HealthDay? { days.first { $0.day == NoteDate.format(Date(), includeTime: false) } }

    var readiness: BodyMath.Readiness {
        BodyMath.readiness(lastSleep: days.first(where: { $0.sleepHours != nil })?.sleepHours,
                           avgSleep: BodyMath.average(days.prefix(7).compactMap(\.sleepHours)),
                           workoutsLast3Days: workouts.filter { $0.start > Date().addingTimeInterval(-3 * 86_400) }.count,
                           restingHR: days.first(where: { $0.restingHR != nil })?.restingHR,
                           avgRestingHR: BodyMath.average(days.prefix(14).compactMap(\.restingHR)))
    }

    var mission: String { BodyMath.mission(for: readiness.level, dayIndex: ReminderPlanner.calendar.ordinality(of: .day, in: .era, for: Date()) ?? 0) }

    var weeklyWeightTrend: [(week: String, kg: Double)] {
        BodyMath.weeklyAverages(days.compactMap { d in d.weightKg.map { (d.day, $0) } })
    }

    var workoutsThisWeek: Int {
        let start = ReminderPlanner.calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return workouts.filter { $0.start >= start }.count
    }

    var lastMoved: Date? { workouts.first?.start }

    // MARK: Jog window (weather + free time)

    struct JogWindow: Equatable { var start: Date; var tempC: Double; var rainChance: Int; var reason: String }

    func refreshJogWindow() async {
        guard flags.isOn(.weather) else { jogWindow = nil; return }
        guard let forecast = await Weather.hourly() else { jogWindow = nil; return }
        let busy = calendar.upcoming.map { ($0.start, $0.end) }
        jogWindow = BodyMath.bestJogWindow(forecast: forecast, busy: busy, now: Date())
    }

    // MARK: HealthKit queries

    private func dailySum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [String: Double] {
        try await statistics(id, unit: unit, options: .cumulativeSum, from: from, to: to) { $0.sumQuantity() }
    }

    private func dailyAverage(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [String: Double] {
        try await statistics(id, unit: unit, options: .discreteAverage, from: from, to: to) { $0.averageQuantity() }
    }

    private func statistics(_ id: HKQuantityTypeIdentifier, unit: HKUnit, options: HKStatisticsOptions, from: Date, to: Date,
                            pick: @escaping @Sendable (HKStatistics) -> HKQuantity?) async throws -> [String: Double] {
        let type = HKQuantityType(id)
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: type, predicate: predicate),
            options: options,
            anchorDate: ReminderPlanner.calendar.startOfDay(for: from),
            intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: health)
        var out: [String: Double] = [:]
        collection.enumerateStatistics(from: from, to: to) { stats, _ in
            if let q = pick(stats) { out[NoteDate.format(stats.startDate, includeTime: false)] = q.doubleValue(for: unit) }
        }
        return out
    }

    private func sleepHours(from: Date, to: Date) async throws -> [String: Double] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: from, end: to))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await descriptor.result(for: health)
        var out: [String: Double] = [:]
        let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepCore.rawValue, HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                                HKCategoryValueSleepAnalysis.asleepREM.rawValue, HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue]
        for s in samples where asleep.contains(s.value) {
            // Attribute sleep to the day it ends on (the morning).
            let key = NoteDate.format(s.endDate, includeTime: false)
            out[key, default: 0] += s.endDate.timeIntervalSince(s.startDate) / 3600
        }
        return out
    }

    private func fetchWorkouts(from: Date) async throws -> [WorkoutRecord] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: from, end: Date()))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 100)
        return try await descriptor.result(for: health).map { w in
            let distance = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meterUnit(with: .kilo))
            let energy = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
            return WorkoutRecord(uuid: w.uuid.uuidString, kind: BodyMath.name(for: w.workoutActivityType), start: w.startDate,
                                 minutes: w.duration / 60, distanceKm: distance, energy: energy,
                                 source: w.sourceRevision.source.name)
        }
    }
}
