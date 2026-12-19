import CoreLocation
import Foundation
import HealthKit

/// Apple Health: save runs (with route), guided sessions and trials, and import runs recorded elsewhere (e.g. Apple Watch).
final class HealthKitManager {
    static let shared = HealthKitManager()
    private let store = HKHealthStore()

    static var available: Bool { HKHealthStore.isHealthDataAvailable() }

    var saveEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthSave") }
        set { UserDefaults.standard.set(newValue, forKey: "healthSave") }
    }

    private var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning)]
    }

    private var readTypes: Set<HKObjectType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.heartRate)]
    }

    func requestAuthorization() async throws {
        guard Self.available else { throw HealthError.unavailable }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
        } catch {
            // Sideloaded builds signed with a free Apple ID may not be granted the HealthKit entitlement.
            if (error as NSError).localizedDescription.localizedCaseInsensitiveContains("entitlement") {
                throw HealthError.notEntitled
            }
            throw error
        }
    }

    enum HealthError: LocalizedError {
        case unavailable, notAllowed, notEntitled
        var errorDescription: String? {
            switch self {
            case .notEntitled:
                return "This copy of Rebel Run wasn't given Apple Health access when it was installed. Install it from Xcode to use Health, or import runs as GPX files."
            case .unavailable: return "Apple Health isn't available on this device."
            case .notAllowed: return "Rebel Run isn't allowed to write to Apple Health. Check Settings › Health › Data Access."
            }
        }
    }

    // MARK: save

    /// Saves a finished run as an outdoor running workout, with its GPS route when there is one.
    func saveRun(start: Date, end: Date, distanceKm: Double, locations: [CLLocation], missionTitle: String?) async throws {
        try await requestAuthorization()
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { throw HealthError.notAllowed }
        let config = HKWorkoutConfiguration()
        config.activityType = .running
        config.locationType = locations.isEmpty ? .unknown : .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        try await builder.beginCollection(at: start)
        let distance = HKQuantitySample(type: HKQuantityType(.distanceWalkingRunning),
                                        quantity: HKQuantity(unit: .meter(), doubleValue: distanceKm * 1000),
                                        start: start, end: end)
        try await builder.addSamples([distance])
        var meta: [String: Any] = [HKMetadataKeyIndoorWorkout: locations.isEmpty]
        if let missionTitle { meta["RebelRunMission"] = missionTitle }
        try await builder.addMetadata(meta)
        try await builder.endCollection(at: end)
        guard let workout = try await builder.finishWorkout() else { return }
        guard !locations.isEmpty else { return }
        let route = HKWorkoutRouteBuilder(healthStore: store, device: .local())
        for chunk in stride(from: 0, to: locations.count, by: 500) {
            try await route.insertRouteData(Array(locations[chunk..<min(chunk + 500, locations.count)]))
        }
        _ = try await route.finishRoute(with: workout, metadata: nil)
    }

    /// Apple Health workout type for a guided session or trial.
    static func activityType(kind: String) -> HKWorkoutActivityType {
        switch kind {
        case "mobility": return .flexibility
        case "trial": return .functionalStrengthTraining
        default: return .functionalStrengthTraining   // bodyweight strength and the Forge
        }
    }

    /// Saves a guided strength / mobility session or a fitness trial as a workout (no route, no distance).
    func saveSession(kind: String, title: String, start: Date, durationSec: Int) async throws {
        try await requestAuthorization()
        guard store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { throw HealthError.notAllowed }
        let config = HKWorkoutConfiguration()
        config.activityType = Self.activityType(kind: kind)
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        let end = start.addingTimeInterval(TimeInterval(max(60, durationSec)))
        try await builder.beginCollection(at: start)
        try await builder.addMetadata([HKMetadataKeyIndoorWorkout: true, "RebelRunSession": title])
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }

    // MARK: import

    struct ImportableRun: Identifiable, Hashable {
        var id: UUID
        var start: Date
        var end: Date
        var distanceKm: Double
        var durationSec: Double
        var source: String
        var workout: HKWorkout
    }

    /// Running workouts from the last `days` days that weren't written by Rebel Run itself.
    func recentRuns(days: Int = 30) async throws -> [ImportableRun] {
        try await requestAuthorization()
        let since = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForWorkouts(with: .running),
            HKQuery.predicateForSamples(withStart: since, end: nil),
        ])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 60)
        let workouts = try await descriptor.result(for: store)
        let ownBundle = Bundle.main.bundleIdentifier ?? ""
        return workouts.compactMap { w in
            guard w.sourceRevision.source.bundleIdentifier != ownBundle else { return nil }
            let meters = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter())
                ?? w.totalDistance?.doubleValue(for: .meter()) ?? 0
            guard meters >= 50 else { return nil }
            return ImportableRun(id: w.uuid, start: w.startDate, end: w.endDate, distanceKm: meters / 1000,
                                 durationSec: w.duration, source: w.sourceRevision.source.name, workout: w)
        }
    }

    /// The workout's GPS route as API segments ([[lat, lon, ms since start]]), or nil if it has none.
    func routeSegments(for workout: HKWorkout) async throws -> [[[Double]]]? {
        let routes: [HKWorkoutRoute] = try await withCheckedThrowingContinuation { c in
            let q = HKSampleQuery(sampleType: HKSeriesType.workoutRoute(), predicate: HKQuery.predicateForObjects(from: workout),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error { c.resume(throwing: error) } else { c.resume(returning: (samples as? [HKWorkoutRoute]) ?? []) }
            }
            store.execute(q)
        }
        guard !routes.isEmpty else { return nil }
        var segments: [[[Double]]] = []
        var total = 0
        for route in routes {
            let locations = try await locations(of: route)
            var seg: [[Double]] = []
            for loc in locations where loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy <= 50 {
                let t = (loc.timestamp.timeIntervalSince(workout.startDate) * 1000).rounded()
                guard t >= 0, total < 28_000 else { continue }
                if let last = seg.last, t <= last[2] { continue }
                seg.append([loc.coordinate.latitude, loc.coordinate.longitude, t])
                total += 1
            }
            if seg.count >= 2 { segments.append(seg) }
        }
        return segments.isEmpty ? nil : Array(segments.prefix(200))
    }

    private func locations(of route: HKWorkoutRoute) async throws -> [CLLocation] {
        try await withCheckedThrowingContinuation { c in
            var all: [CLLocation] = []
            var finished = false
            let q = HKWorkoutRouteQuery(route: route) { _, batch, done, error in
                guard !finished else { return }
                if let error { finished = true; c.resume(throwing: error); return }
                all.append(contentsOf: batch ?? [])
                if done { finished = true; c.resume(returning: all) }
            }
            store.execute(q)
        }
    }
}
