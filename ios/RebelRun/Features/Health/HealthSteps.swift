import Foundation
import HealthKit

/// Apple Health step counts: daily totals from the iPhone and Apple Watch feed the daily steps goal.
final class HealthSteps {
    static let shared = HealthSteps()
    private let store = HKHealthStore()
    private let stepCount = HKQuantityType(.stepCount)

    struct DaySteps: Hashable { let date: String; let steps: Int }

    var syncEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthStepsSync") }
        set {
            UserDefaults.standard.set(newValue, forKey: "healthStepsSync")
            if !newValue { lastImport = nil }
        }
    }

    private var lastImport: Date? {
        get { UserDefaults.standard.object(forKey: "healthStepsLastImport") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "healthStepsLastImport") }
    }

    /// Steps change all day, so refresh at most every 15 minutes.
    var importDue: Bool { lastImport.map { Date().timeIntervalSince($0) > 900 } ?? true }

    func requestAuthorization() async throws {
        guard HealthKitManager.available else { throw HealthKitManager.HealthError.unavailable }
        do {
            try await store.requestAuthorization(toShare: [], read: [stepCount])
        } catch {
            if (error as NSError).localizedDescription.localizedCaseInsensitiveContains("entitlement") {
                throw HealthKitManager.HealthError.notEntitled
            }
            throw error
        }
    }

    /// Daily step totals for the last `days` local days, today included. Health merges iPhone and Watch counts.
    func dailySteps(days: Int) async throws -> [DaySteps] {
        try await requestAuthorization()
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -(max(1, days) - 1), to: todayStart) ?? todayStart
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: stepCount, predicate: HKQuery.predicateForSamples(withStart: start, end: nil)),
            options: .cumulativeSum,
            anchorDate: todayStart,
            intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: store)
        return collection.statistics().compactMap { stats in
            let n = Int(stats.sumQuantity()?.doubleValue(for: .count()) ?? 0)
            return n > 0 ? DaySteps(date: Fmt.isoDate(stats.startDate), steps: min(n, 150_000)) : nil
        }
    }

    /// Sends recent daily totals to the server. `today` is the server's idea of today for this pilot,
    /// so a phone in another time zone never sends a "future" day. Returns nil when there was nothing to send.
    func importRecent(api: APIClient, today: String) async throws -> StepsState? {
        let days = lastImport.map { min(30, Int(Date().timeIntervalSince($0) / 86_400) + 2) } ?? 30
        let earliest = Fmt.isoDate(Calendar.current.date(byAdding: .day, value: -58, to: Fmt.parseDate(today)) ?? Date())
        let rows = try await dailySteps(days: days).filter { $0.date <= today && $0.date >= earliest }
        guard !rows.isEmpty else {
            lastImport = Date()
            return nil
        }
        let payload: [[String: Any]] = rows.suffix(62).map { ["date": $0.date, "steps": $0.steps] }
        let state: StepsState = try await api.postJSON("/steps/import", json: ["days": payload])
        lastImport = Date()
        return state
    }
}
