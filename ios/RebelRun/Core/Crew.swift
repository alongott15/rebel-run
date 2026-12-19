import Foundation

/// The cast of Rebel Run. All characters, names and lines are original.
/// The data lives in Resources/Data/crew.json (exported from the web app so both clients tell the same story).
struct Voice: Codable, Hashable { var pitch: Double; var rate: Double; var prefer: [String] }

struct Character: Codable, Hashable, Identifiable {
    var code: String
    var name: String
    var role: String
    var faction: String
    var planet: String?
    var bio: String
    var quote: String
    var accent: String
    var voice: Voice
    var arrive: String?
    var liberate: String?
    var start: [String]
    var km: [String]
    var target: [String]
    var intro: String?
    var taunts: [String]
    var defeat: [String]
    var id: String { code }
    var isBoss: Bool { faction == "dominion" }
}

struct StoryEvent: Hashable, Identifiable {
    var code: String
    var speaker: Character
    var kicker: String
    var text: String
    var intercept: (speaker: Character, text: String)?
    var id: String { code }

    static func == (a: StoryEvent, b: StoryEvent) -> Bool { a.code == b.code }
    func hash(into h: inout Hasher) { h.combine(code) }
}

enum Crew {
    private struct File: Codable {
        var cast: [Character]
        var planetCast: [String: [String: String]]
        var planetOrder: [String]
    }

    private static let file: File = {
        guard let url = Bundle.main.url(forResource: "crew", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(File.self, from: data) else {
            return File(cast: [], planetCast: [:], planetOrder: [])
        }
        return f
    }()

    static let all: [Character] = file.cast
    static let byCode: [String: Character] = Dictionary(uniqueKeysWithValues: file.cast.map { ($0.code, $0) })
    static let planetOrder: [String] = file.planetOrder

    static func get(_ code: String) -> Character? { byCode[code] }
    static func ally(of planet: String) -> Character? { file.planetCast[planet]?["ally"].flatMap { byCode[$0] } }
    static func boss(of planet: String) -> Character? { file.planetCast[planet]?["boss"].flatMap { byCode[$0] } }

    static func fill(_ text: String, name: String) -> String {
        text.replacingOccurrences(of: "{name}", with: name.split(separator: " ").first.map(String.init) ?? name)
    }

    static func pick(_ arr: [String], seed: Int) -> String? {
        arr.isEmpty ? nil : arr[abs(seed) % arr.count]
    }

    static let introText = "Welcome to the Rebel Run, {name}. The Dominion of Stillness jams every channel in the galaxy, so our messages travel the old way — on foot, carried by couriers like you. Your route ends on Aurelia Prime, on race day. Start slow. Stay consistent. And never let them make you stand still."
    static let finaleText = "Message delivered. Forty-two kilometres, and the Dominion couldn't stop you. The galaxy is moving again — and you, {name}, are a Legend of the Long Run."

    /// The next unseen story transmission for this pilot, if any.
    static func nextStoryEvent(_ d: Dashboard, seen: [String], name: String) -> StoryEvent? {
        guard let vela = get("vela"), let vane = get("vane") else { return nil }
        let has = { (c: String) in seen.contains(c) }
        let unlocked = Set(d.game.unlockedCodes)
        if !has("intro") {
            return StoryEvent(code: "intro", speaker: vela, kicker: "Incoming transmission · Rebel Command",
                              text: fill(introText, name: name), intercept: (vane, vane.quote))
        }
        if unlocked.contains("legend") && !has("finale") {
            return StoryEvent(code: "finale", speaker: vela, kicker: "Priority transmission · Rebel Command",
                              text: fill(finaleText, name: name), intercept: (vane, pick(vane.defeat, seed: 0) ?? ""))
        }
        for planet in planetOrder.prefix(5) where unlocked.contains("liberated_\(planet)") && !has("liberate_\(planet)") {
            guard let ally = ally(of: planet), let boss = boss(of: planet) else { continue }
            return StoryEvent(code: "liberate_\(planet)", speaker: ally, kicker: "Planet liberated",
                              text: fill(ally.liberate ?? "", name: name), intercept: (boss, pick(boss.defeat, seed: 1) ?? ""))
        }
        if let p = d.plan?.planet, p.code == "forge" {
            guard !has("arrive_forge"), let brakka = get("brakka") else { return nil }
            return StoryEvent(code: "arrive_forge", speaker: brakka, kicker: "Incoming transmission · The Forge",
                              text: fill(brakka.arrive ?? "", name: name), intercept: nil)
        }
        if let p = d.plan?.planet, !has("arrive_\(p.code)"), let ally = ally(of: p.code), let boss = boss(of: p.code) {
            return StoryEvent(code: "arrive_\(p.code)", speaker: ally, kicker: "Arriving on \(p.name)",
                              text: fill(ally.arrive ?? "", name: name), intercept: (boss, boss.intro ?? boss.quote))
        }
        return nil
    }

    /// Characters the pilot has met, given which planets they've reached.
    static func met(reached: Set<String>, seen: [String]) -> Set<String> {
        var out: Set<String> = ["bx42", "vela", "vane", "juno"]
        if seen.contains("arrive_forge") { out.insert("brakka") }
        for planet in planetOrder where reached.contains(planet) || seen.contains("arrive_\(planet)") {
            if let a = ally(of: planet) { out.insert(a.code) }
            if let b = boss(of: planet) { out.insert(b.code) }
        }
        return out
    }
}

/// BX-42, your coaching droid: short contextual messages.
enum Droid {
    static let tips = [
        "Easy days easy, hard days hard. Most of your kilometres should feel almost too slow.",
        "If you can't speak in full sentences, you're not on an easy run anymore. Throttle back.",
        "Sleep is the most powerful recovery tech in the galaxy. Aim for 7–9 hours.",
        "New shoes? Break them in on short runs before trusting them on a boss mission.",
        "Practise fuelling on long runs. Race day is no time to test a new gel.",
        "Sore for more than three days, or pain that changes how you run? Rest and get it checked.",
        "Cadence tip: short, quick, light steps are kinder to your knees than long strides.",
        "Hydrate before you're thirsty on warm days, and add salt on runs over 90 minutes.",
        "Strength work twice a week cuts injury risk — that's why Droid Maintenance missions exist.",
        "Consistency beats intensity. Showing up every week is how marathoners are made.",
    ]

    static func dailyTip(_ todayIso: String) -> String {
        let n = todayIso.split(separator: "-").compactMap { Int($0) }.reduce(0, +)
        return tips[n % tips.count]
    }

    static func message(_ d: Dashboard, name: String) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? name
        let g = d.game
        if let scan = d.recovery.today, scan.pain || scan.level == "red" {
            return "Med-bay scan flagged you, \(first). \(d.recovery.advice.headline). Your health outranks any mission."
        }
        if g.heat.level == "hot" {
            return "Reactor temperature critical, \(first). This week is \(String(format: "%.1f", g.heat.ratio))× your usual load. Keep today easy — injuries end more campaigns than slow runs ever did."
        }
        if let p = d.plan, p.daysToRace == 0 { return "Race day, \(first). Start slow, fuel early, and enjoy every kilometre. You earned this." }
        if let p = d.plan, p.daysToRace > 0, p.daysToRace <= 7 {
            return "\(p.daysToRace) day\(p.daysToRace == 1 ? "" : "s") to the final jump. The hard work is banked — now we rest, sleep and stay calm."
        }
        let todayRun = d.todayMissions.first(where: \.isRun)
        if let r = todayRun, r.status == "completed" || r.status == "partial" {
            return r.status == "completed"
                ? "Mission complete. Excellent flying, \(first). Refuel with some protein and carbs and let the repairs begin."
                : "Partial mission logged — that still counts. Every kilometre moves the campaign forward."
        }
        let missedRecently = d.week.missions.contains { $0.status == "missed" && $0.isRun }
        if let r = todayRun {
            switch r.kind {
            case "long":
                return "Boss detected: \(r.title.replacingOccurrences(of: "Boss: ", with: "")). Start slower than feels right — bosses are outlasted, not out-sprinted."
            case "runwalk":
                return "Today we cross the dunes in bursts. Walk breaks are a strategy, not a weakness, \(first)."
            case "tempo", "intervals", "fartlek", "hills":
                return "Quality mission today. Warm up properly, stay controlled, and stop a rep early if your form breaks."
            case "race":
                return "This is it. The capital awaits."
            default:
                return missedRecently
                    ? "We missed a mission earlier this week. No shame — even the best pilots take detours. Today is a fresh jump."
                    : "Patrol run on the schedule. Keep it conversational and enjoy the ride."
            }
        }
        if missedRecently { return "Even the best pilots take detours. No catch-up heroics — just fly the next mission as planned." }
        if g.streak.current >= 2 { return "Hyperlane streak: \(g.streak.current) weeks. The galaxy is starting to talk about you, \(first)." }
        if g.heat.level == "cooling" { return "Engines are cooling — your recent volume dipped. A gentle patrol run will warm them back up." }
        if let trial = d.todayMissions.first(where: \.isTrial), !trial.isDone {
            return "Trial day at the Forge, \(first). Warm up, give each test an honest effort, and the levels sort themselves out."
        }
        if d.todayMissions.contains(where: { $0.isForge && !$0.isDone }) {
            return "Forge session on the schedule. Clean reps over fast reps, and swap a move easier or harder whenever you need to."
        }
        if d.todayMissions.contains(where: { $0.kind == "strength" }) { return "Droid maintenance day. Twenty minutes of strength keeps the hull together for 42 km." }
        return "Med-bay day. Rest is when your legs rebuild stronger. Hydrate, stretch, and sleep well."
    }
}
