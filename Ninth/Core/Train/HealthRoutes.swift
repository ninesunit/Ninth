import Foundation
import HealthKit
import CoreLocation

/// GPS routes of runs recorded by other apps (Strava, Apple Workout…) via Apple Health.
/// Cached on disk so the map opens instantly next time.
enum HealthRoutes {
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var locs: [CLLocation] = []
        var resumed = false
    }

    nonisolated(unsafe) private static let store = HKHealthStore()
    private static var cacheDir: URL {
        let d = Paths.applicationSupport.appendingPathComponent("RouteCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func cached(_ uuid: String) -> [TrainMath.RunPoint]? {
        guard let d = try? Data(contentsOf: cacheDir.appendingPathComponent("\(uuid).json")) else { return nil }
        return try? JSONDecoder().decode([TrainMath.RunPoint].self, from: d)
    }

    /// Loads (and caches) the route of a Health workout. Empty if it has none.
    static func route(for uuid: String) async -> [TrainMath.RunPoint] {
        if let c = cached(uuid) { return c }
        guard HKHealthStore.isHealthDataAvailable(), let id = UUID(uuidString: uuid) else { return [] }
        let workout: HKWorkout? = await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: .workoutType(), predicate: HKQuery.predicateForObject(with: id), limit: 1, sortDescriptors: nil) { _, s, _ in
                c.resume(returning: s?.first as? HKWorkout)
            }
            store.execute(q)
        }
        guard let workout else { return [] }
        let routes: [HKWorkoutRoute] = await withCheckedContinuation { c in
            let q = HKSampleQuery(sampleType: HKSeriesType.workoutRoute(), predicate: HKQuery.predicateForObjects(from: workout),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                c.resume(returning: (s as? [HKWorkoutRoute]) ?? [])
            }
            store.execute(q)
        }
        var points: [TrainMath.RunPoint] = []
        for r in routes {
            let locs: [CLLocation] = await withCheckedContinuation { c in
                let box = Box()
                let q = HKWorkoutRouteQuery(route: r) { _, batch, done, error in
                    box.lock.lock()
                    if let batch { box.locs.append(contentsOf: batch) }
                    let finish = (done || error != nil) && !box.resumed
                    if finish { box.resumed = true }
                    let out = box.locs
                    box.lock.unlock()
                    if finish { c.resume(returning: out) }
                }
                store.execute(q)
            }
            let t0 = workout.startDate
            points += locs.map { TrainMath.RunPoint(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude, alt: $0.altitude, t: $0.timestamp.timeIntervalSince(t0)) }
        }
        points = TrainMath.thin(points, maxPoints: 1500)
        if let d = try? JSONEncoder().encode(points) { try? d.write(to: cacheDir.appendingPathComponent("\(uuid).json")) }
        return points
    }
}
