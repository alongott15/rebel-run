import Foundation
import HealthKit

/// Apple Health body weight: reads weigh-ins from smart scales and other apps, and writes the ones logged in Rebel Run.
final class HealthBody {
    static let shared = HealthBody()
    private let store = HKHealthStore()
    private let bodyMass = HKQuantityType(.bodyMass)
    private let kgUnit = HKUnit.gramUnit(with: .kilo)

    struct DayWeight: Hashable { let date: String; let kg: Double }

    var syncEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthBodySync") }
        set {
            UserDefaults.standard.set(newValue, forKey: "healthBodySync")
            if !newValue { lastImport = nil }
        }
    }

    private var lastImport: Date? {
        get { UserDefaults.standard.object(forKey: "healthBodyLastImport") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "healthBodyLastImport") }
    }

    /// At most one automatic import per hour.
    var importDue: Bool { lastImport.map { Date().timeIntervalSince($0) > 3600 } ?? true }

    func requestAuthorization() async throws {
        guard HealthKitManager.available else { throw HealthKitManager.HealthError.unavailable }
        do {
            try await store.requestAuthorization(toShare: [bodyMass], read: [bodyMass])
        } catch {
            if (error as NSError).localizedDescription.localizedCaseInsensitiveContains("entitlement") {
                throw HealthKitManager.HealthError.notEntitled
            }
            throw error
        }
    }

    /// The latest reading per local day over the last `days` days, skipping samples Rebel Run wrote itself.
    func dailyWeights(days: Int) async throws -> [DayWeight] {
        try await requestAuthorization()
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: bodyMass, predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)],
            limit: 3000)
        let samples = try await descriptor.result(for: store)
        let own = Bundle.main.bundleIdentifier ?? ""
        var byDay: [String: Double] = [:]
        for s in samples where s.sourceRevision.source.bundleIdentifier != own {
            let value = s.quantity.doubleValue(for: kgUnit)
            guard value >= 30, value <= 300 else { continue }
            byDay[Fmt.isoDate(s.startDate)] = value   // samples are sorted, so the day's latest wins
        }
        return byDay.keys.sorted().compactMap { d in byDay[d].map { DayWeight(date: d, kg: ($0 * 100).rounded() / 100) } }
    }

    /// Sends recent Health weigh-ins to the server. Returns nil when there was nothing new to send.
    func importRecent(api: APIClient) async throws -> BodyImportResponse? {
        let days = lastImport.map { min(365, Int(Date().timeIntervalSince($0) / 86_400) + 2) } ?? 90
        let weights = try await dailyWeights(days: days)
        lastImport = Date()
        guard !weights.isEmpty else { return nil }
        let entries: [[String: Any]] = weights.suffix(400).map { ["date": $0.date, "weight_kg": $0.kg] }
        return try await api.postJSON("/body/entries/import", json: ["entries": entries])
    }

    /// Writes a weigh-in logged in Rebel Run, replacing any earlier Rebel Run reading for that day.
    func save(kilograms value: Double, on isoDay: String) async throws {
        try await requestAuthorization()
        guard store.authorizationStatus(for: bodyMass) == .sharingAuthorized else { throw HealthKitManager.HealthError.notAllowed }
        try? await deleteOwn(on: isoDay)
        let day = Fmt.parseDate(isoDay)
        let cal = Calendar.current
        let when = cal.isDateInToday(day) ? Date() : (cal.date(byAdding: .hour, value: 8, to: cal.startOfDay(for: day)) ?? day)
        let sample = HKQuantitySample(type: bodyMass, quantity: HKQuantity(unit: kgUnit, doubleValue: value),
                                      start: when, end: when, metadata: [HKMetadataKeyWasUserEntered: true])
        try await store.save(sample)
    }

    /// Removes Rebel Run's own body-weight samples for one day (when a weigh-in is deleted or replaced).
    func deleteOwn(on isoDay: String) async throws {
        guard store.authorizationStatus(for: bodyMass) == .sharingAuthorized else { return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Fmt.parseDate(isoDay))
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: start, end: end),
        ])
        let _: Int = try await withCheckedThrowingContinuation { c in
            store.deleteObjects(of: bodyMass, predicate: predicate) { _, count, error in
                if let error { c.resume(throwing: error) } else { c.resume(returning: count) }
            }
        }
    }
}
