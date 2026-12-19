import Foundation
import HealthKit

/// Last night's sleep from Apple Health (iPhone, Apple Watch or a sleep app), used to prefill the
/// med-bay check-in. Read-only, opt-in, and nothing about sleep is sent to the server except the 1–5 rating.
final class HealthSleep {
    static let shared = HealthSleep()
    private let store = HKHealthStore()
    private let sleepType = HKCategoryType(.sleepAnalysis)

    var prefillEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "healthSleepPrefill") }
        set { UserDefaults.standard.set(newValue, forKey: "healthSleepPrefill") }
    }

    func requestAuthorization() async throws {
        guard HealthKitManager.available else { throw HealthKitManager.HealthError.unavailable }
        do {
            try await store.requestAuthorization(toShare: [], read: [sleepType])
        } catch {
            if (error as NSError).localizedDescription.localizedCaseInsensitiveContains("entitlement") {
                throw HealthKitManager.HealthError.notEntitled
            }
            throw error
        }
    }

    /// Hours asleep → the med-bay's 1 (terrible) … 5 (great) sleep rating.
    static func rating(hours: Double) -> Int {
        switch hours {
        case ..<5: return 1
        case ..<6: return 2
        case ..<7: return 3
        case ..<8: return 4
        default: return 5
        }
    }

    /// Total time covered by the intervals, counting overlaps once (Watch and iPhone often both record the night).
    static func mergedSeconds(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: DateInterval?
        for i in intervals.sorted(by: { $0.start < $1.start }) {
            if let c = current, i.start <= c.end {
                current = DateInterval(start: c.start, end: max(c.end, i.end))
            } else {
                if let c = current { total += c.duration }
                current = i
            }
        }
        if let c = current { total += c.duration }
        return total
    }

    /// Seconds asleep between 18:00 yesterday and 14:00 today, or nil when Health has no sleep for that night.
    func lastNight(now: Date = Date()) async throws -> TimeInterval? {
        try await requestAuthorization()
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let from = cal.date(byAdding: .hour, value: -6, to: today),
              let to = cal.date(byAdding: .hour, value: 14, to: today) else { return nil }
        let asleep = HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue)
        let predicate = HKQuery.predicateForSamples(withStart: from, end: min(to, now))
        let descriptor = HKSampleQueryDescriptor(predicates: [.categorySample(type: sleepType, predicate: predicate)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await descriptor.result(for: store)
        let intervals = samples.filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let seconds = Self.mergedSeconds(intervals)
        return seconds >= 1800 ? seconds : nil
    }
}
