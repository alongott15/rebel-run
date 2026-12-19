import Foundation

/// What this install was signed with: read from the embedded provisioning profile.
///
/// Sideloaded copies (Sideloadly, AltStore, a free Apple ID in Xcode) stop opening when the profile
/// expires after 7 days, and the installer may rename the App Group, so both come from here at run time.
struct ProvisioningInfo: Equatable {
    var expiration: Date?
    var appGroups: [String]
    var teamName: String?

    static let current: ProvisioningInfo? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return parse(data)
    }()

    /// The profile is a signed (CMS) envelope around an XML property list; the plist is plain text inside it.
    static func parse(_ data: Data) -> ProvisioningInfo? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any] else { return nil }
        let entitlements = plist["Entitlements"] as? [String: Any] ?? [:]
        return ProvisioningInfo(
            expiration: plist["ExpirationDate"] as? Date,
            appGroups: entitlements["com.apple.security.application-groups"] as? [String] ?? [],
            teamName: plist["TeamName"] as? String
        )
    }
}

/// Data the app shares with its widgets through an App Group container.
enum SharedStore {
    private static let fileName = "widget-snapshot.json"

    /// The App Group this install may use: from the provisioning profile (what the installer actually granted),
    /// then AltStore's rewritten list, then the one the project declares (simulator and Xcode builds).
    static var groupID: String? {
        var candidates: [String] = ProvisioningInfo.current?.appGroups ?? []
        candidates += Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        if let declared = Bundle.main.object(forInfoDictionaryKey: "RebelRunAppGroup") as? String, !declared.contains("$(") {
            candidates.append(declared)
        }
        let usable = candidates.filter { !$0.contains("*") }
        return usable.first { $0.localizedCaseInsensitiveContains("rebelrun") } ?? usable.first
    }

    static var containerURL: URL? {
        guard let id = groupID else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    static var available: Bool { containerURL != nil }

    static func write(_ snapshot: WidgetSnapshot) {
        guard let dir = containerURL, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: dir.appendingPathComponent(fileName), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func read() -> WidgetSnapshot? {
        guard let dir = containerURL, let data = try? Data(contentsOf: dir.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func clear() {
        guard let dir = containerURL else { return }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName))
    }
}

/// Today at a glance, written by the app whenever the dashboard loads.
struct WidgetSnapshot: Codable, Equatable {
    struct Mission: Codable, Equatable {
        var title: String
        /// "run", "boss", "forge", "trial", "strength" or "rest".
        var kind: String
        var detail: String
        var done: Bool
    }

    var updatedAt: Date
    /// The pilot's local date (YYYY-MM-DD) the snapshot describes.
    var day: String
    var mission: Mission?
    var next: Mission?
    /// Date (YYYY-MM-DD) of `next`.
    var nextDate: String?
    var steps: Int?
    var stepGoal: Int?
    var streakWeeks: Int
    var rank: String
    var bladeHex: String

    /// Steps progress 0...1, or nil when there's no goal or count.
    var stepProgress: Double? {
        guard let steps, let stepGoal, stepGoal > 0 else { return nil }
        return min(1, Double(steps) / Double(stepGoal))
    }

    /// The same snapshot seen on a later day: yesterday's mission and steps no longer apply,
    /// and the next mission becomes today's once its day comes.
    func asOf(_ today: String) -> WidgetSnapshot {
        guard today > day else { return self }
        var s = self
        s.mission = nil
        s.steps = nil
        if let date = nextDate, date <= today {
            if date == today { s.mission = next }
            s.next = nil
            s.nextDate = nil
        }
        return s
    }

    /// "Today", "Tomorrow", a weekday within the week, else "12 Jan".
    func nextLabel(today: String) -> String? {
        guard let nextDate, let from = Self.parse(today), let to = Self.parse(nextDate) else { return nil }
        let days = Self.calendar.dateComponents([.day], from: from, to: to).day ?? 0
        switch days {
        case ...0: return "Today"
        case 1: return "Tomorrow"
        case 2..<7: return to.formatted(Self.utc(.dateTime.weekday(.wide)))
        default: return to.formatted(Self.utc(.dateTime.day().month(.abbreviated)))
        }
    }

    static func dayString(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC") ?? .current
        return c
    }()

    private static func utc(_ style: Date.FormatStyle) -> Date.FormatStyle {
        var style = style
        style.timeZone = calendar.timeZone
        return style
    }

    private static func parse(_ iso: String) -> Date? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static let preview = WidgetSnapshot(
        updatedAt: Date(), day: "2026-12-19",
        mission: Mission(title: "Easy patrol", kind: "run", detail: "5 km · easy", done: false),
        next: Mission(title: "Forge: full body", kind: "forge", detail: "25 min", done: false), nextDate: "2026-12-20",
        steps: 6420, stepGoal: 8000, streakWeeks: 3, rank: "Pathfinder", bladeHex: "#49e6ff"
    )
}
