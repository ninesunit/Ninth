import Foundation
import HealthKit
import CoreLocation

/// Saves Ninth's own workouts to Apple Health (strength sessions and GPS runs with routes).
/// Asks for write permission once; failures are logged, never fatal.
enum HealthWriter {
    nonisolated(unsafe) static let store = HKHealthStore()

    static var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.activeEnergyBurned)]
    }

    static func requestWrite() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: [])
            return store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
        } catch {
            Log.warning("Health write permission failed: \(error.localizedDescription)", category: "train")
            return false
        }
    }

    /// Strength workout. Energy is a rough estimate (~5 kcal/min) so rings still count it.
    static func saveStrength(start: Date, end: Date) async -> Bool {
        guard await requestWrite() else { return false }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            let kcal = max(1, end.timeIntervalSince(start) / 60 * 5)
            let energy = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned), quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: start, end: end)
            try await builder.addSamples([energy])
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
            return true
        } catch {
            Log.warning("Saving strength workout to Health failed: \(error.localizedDescription)", category: "train")
            return false
        }
    }

    /// Outdoor run with distance, estimated energy and the GPS route.
    static func saveRun(start: Date, end: Date, meters: Double, points: [TrainMath.RunPoint]) async -> Bool {
        guard await requestWrite() else { return false }
        let config = HKWorkoutConfiguration()
        config.activityType = .running
        config.locationType = .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        let routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: .local())
        do {
            try await builder.beginCollection(at: start)
            let distance = HKQuantitySample(type: HKQuantityType(.distanceWalkingRunning), quantity: HKQuantity(unit: .meter(), doubleValue: meters), start: start, end: end)
            let energy = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned), quantity: HKQuantity(unit: .kilocalorie(), doubleValue: max(1, meters / 1000 * 62)), start: start, end: end)
            try await builder.addSamples([distance, energy])
            try await builder.endCollection(at: end)
            let locations = points.map {
                CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon), altitude: $0.alt,
                           horizontalAccuracy: 10, verticalAccuracy: 10, timestamp: Date(timeIntervalSince1970: $0.t))
            }
            if !locations.isEmpty { try await routeBuilder.insertRouteData(locations) }
            if let workout = try await builder.finishWorkout(), !locations.isEmpty {
                _ = try await routeBuilder.finishRoute(with: workout, metadata: nil)
            }
            return true
        } catch {
            Log.warning("Saving run to Health failed: \(error.localizedDescription)", category: "train")
            return false
        }
    }
}
