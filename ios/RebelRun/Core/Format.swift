import Foundation

enum Fmt {
    static let kmPerMile = 1.609344
    static let dayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let dayNamesLong = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func dist(_ km: Double?, _ units: Units, digits: Int = 1) -> String {
        guard let km else { return "—" }
        let v = units == .mi ? km / kmPerMile : km
        return v >= 100 ? String(format: "%.0f", v) : String(format: "%.\(digits)f", v)
    }

    /// Like `dist` but drops a trailing ".0" — for planned targets ("5 km", "12.5 km").
    static func distShort(_ km: Double?, _ units: Units) -> String {
        let s = dist(km, units)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
    }

    static func unit(_ units: Units) -> String { units == .mi ? "mi" : "km" }
    static func paceUnit(_ units: Units) -> String { units == .mi ? "/mi" : "/km" }

    static func toKm(_ value: Double, _ units: Units) -> Double { units == .mi ? value * kmPerMile : value }

    /// h:mm:ss or m:ss
    static func clock(_ totalSec: Double) -> String {
        let s = max(0, Int(totalSec.rounded()))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    static func humanDuration(_ totalSec: Double) -> String {
        let m = Int((totalSec / 60).rounded())
        if m < 60 { return "\(m) min" }
        let h = m / 60, rem = m % 60
        return rem > 0 ? "\(h) h \(rem) min" : "\(h) h"
    }

    /// Pace from seconds-per-km into the pilot's units, e.g. "6:12".
    static func pace(_ secPerKm: Double?, _ units: Units) -> String {
        guard let s = secPerKm, s.isFinite, s > 0, s <= 3600 else { return "—:—" }
        return clock(units == .mi ? s * kmPerMile : s)
    }

    static func paceRange(_ r: [Double], _ units: Units) -> String {
        guard r.count == 2 else { return "—" }
        return "\(pace(r[0], units))–\(pace(r[1], units))"
    }

    // MARK: dates (API dates are local "YYYY-MM-DD" strings)

    static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    static func parseDate(_ iso: String) -> Date {
        let parts = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? Date()
    }

    static func isoDate(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }

    static func addDays(_ iso: String, _ n: Int) -> String {
        isoDate(calendar.date(byAdding: .day, value: n, to: parseDate(iso)) ?? Date())
    }

    /// Monday = 0 … Sunday = 6
    static func weekdayIndex(_ iso: String) -> Int {
        (calendar.component(.weekday, from: parseDate(iso)) + 5) % 7
    }

    static func shortDate(_ iso: String) -> String {
        parseDate(iso).formatted(.dateTime.day().month(.abbreviated))
    }

    static func longDate(_ iso: String) -> String {
        parseDate(iso).formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    static func relativeDay(_ iso: String, today: String) -> String {
        let diff = calendar.dateComponents([.day], from: parseDate(today), to: parseDate(iso)).day ?? 0
        switch diff {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case 2..<7: return dayNamesLong[weekdayIndex(iso)]
        default: return shortDate(iso)
        }
    }

    static func timestamp(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: iso) { return d }
        // Naive UTC timestamps ("2026-05-01T07:30:00")
        f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        f.timeZone = TimeZone(identifier: "UTC")
        return f.date(from: String(iso.prefix(19)))
    }

    static func dateTime(_ iso: String) -> String {
        guard let d = timestamp(iso) else { return iso }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    static func isoTimestamp(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }

    static let kindLabel: [String: String] = [
        "runwalk": "Run / walk", "easy": "Easy run", "strides": "Easy + strides", "long": "Long run",
        "tempo": "Tempo", "intervals": "Intervals", "fartlek": "Fartlek", "hills": "Hills",
        "shakeout": "Shakeout", "race": "Race day", "strength": "Strength", "trial": "Fitness trial",
    ]

    static func kind(_ k: String?) -> String { k.flatMap { kindLabel[$0] } ?? "Run" }

    static func missionTarget(_ m: Mission, _ units: Units) -> String {
        if m.kind == "strength" || m.kind == "trial" { return m.targetDurationSec.map { humanDuration(Double($0)) } ?? "" }
        if m.phase == "foundation", let sec = m.targetDurationSec {
            let approx = m.targetDistanceKm.map { " · ≈\(distShort($0, units)) \(unit(units))" } ?? ""
            return humanDuration(Double(sec)) + approx
        }
        if let km = m.targetDistanceKm { return "\(distShort(km, units)) \(unit(units))" }
        if let sec = m.targetDurationSec { return humanDuration(Double(sec)) }
        return ""
    }

    static func greeting(_ now: Date = Date()) -> String {
        let h = calendar.component(.hour, from: now)
        if h < 5 { return "Late patrol" }
        if h < 12 { return "Good morning" }
        if h < 18 { return "Good afternoon" }
        return "Good evening"
    }

    static func phaseName(_ phase: String) -> String {
        switch phase {
        case "foundation": return "Foundation"
        case "base": return "Base building"
        case "build": return "Build"
        case "peak": return "Peak"
        case "taper": return "Taper"
        case "race": return "Race week"
        case "forge": return "The Forge"
        default: return phase.capitalized
        }
    }
}
