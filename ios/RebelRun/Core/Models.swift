import Foundation

// Codable mirrors of the Rebel Run API. JSON keys are snake_case and decoded with
// `.convertFromSnakeCase`, so `display_name` becomes `displayName`.

enum Units: String, Codable, CaseIterable { case km, mi }

enum Ability: String, Codable, CaseIterable, Identifiable {
    case couch, returning, base, trained
    var id: String { rawValue }
    var title: String {
        switch self {
        case .couch: return "New recruit"
        case .returning: return "Returning runner"
        case .base: return "Regular runner"
        case .trained: return "Seasoned pilot"
        }
    }
    var detail: String {
        switch self {
        case .couch: return "Little or no running right now. We start with run/walk."
        case .returning: return "Ran before, but it's been a while. Rebuild safely."
        case .base: return "Running 2–3 times a week, 5 km feels fine."
        case .trained: return "Running 4+ times a week, comfortable at 10 km+."
        }
    }
}

struct ShipLoadout: Codable, Hashable { var hull: String; var engine: String; var paint: String }

struct Profile: Codable, Hashable {
    var units: Units
    var bladeColor: String
    var ability: Ability
    var daysPerWeek: Int
    var longRunDay: Int
    var raceDate: String?
    var raceName: String?
    var goalTimeSec: Int?
    var recent5kSec: Int?
    var timezone: String
    var reminderTime: String
    var onboarded: Bool
    var introSeen: Bool
    var droidSkin: String
    var title: String
    var ship: ShipLoadout
    var storySeen: [String]
    var bodyEnabled: Bool?
    var bodyDisplay: String?
    var trainingFocus: String?
    var weatherCity: String?
    var isBodyweightFocus: Bool { trainingFocus == "bodyweight" }
}

struct User: Codable, Hashable {
    var id: String
    var email: String
    var displayName: String
    var createdAt: String
    var hasPassword: Bool
    var passkeyCount: Int
    var calendarEnabled: Bool
    var profile: Profile

    var firstName: String { displayName.split(separator: " ").first.map(String.init) ?? displayName }
}

struct AuthConfig: Codable { var registration: String; var appName: String? }

struct Segment: Codable, Hashable { var kind: String; var sec: Int }

struct Structure: Codable, Hashable {
    var type: String?
    var zone: String?
    var warmupSec: Int?
    var cooldownSec: Int?
    var reps: Int?
    var segments: [Segment]?
    var warmupKm: Double?
    var mainKm: Double?
    var cooldownKm: Double?
    var mpKm: Double?
    // Forge sessions and trials
    var routine: String?
    var block: Int?
    var blockWeek: Int?
    var baseline: Bool?
}

struct MissionRunRef: Codable, Hashable { var id: String; var distanceKm: Double; var durationSec: Int }

struct Mission: Codable, Hashable, Identifiable {
    var id: String
    var date: String
    var weekIndex: Int
    var phase: String
    var planet: String
    var kind: String
    var title: String
    var briefing: String
    var instructions: String
    var intensity: String
    var targetDistanceKm: Double?
    var targetDurationSec: Int?
    var structure: Structure?
    var status: String
    var xp: Int
    var run: MissionRunRef?

    var isRun: Bool { kind != "strength" && kind != "trial" }
    var isTrial: Bool { kind == "trial" }
    /// A Forge bodyweight session or a monthly fitness trial.
    var isForge: Bool { isTrial || (kind == "strength" && structure?.type == "forge") }
    var isBoss: Bool { kind == "long" || kind == "race" }
    var isDone: Bool { ["completed", "partial", "attempted", "done"].contains(status) }
    var canLaunch: Bool { isRun && !isDone && status != "skipped" }
}

struct Paces: Codable, Hashable {
    var easy: [Double]
    var long: [Double]
    var marathon: Double
    var tempo: [Double]
    var interval: [Double]
    var projectedMarathonSec: Double
}

struct WeekSummary: Codable, Hashable {
    var week: Int; var phase: String; var planet: String; var start: String
    var km: Double; var longRunKm: Double; var cutback: Bool
}

struct PhaseSpan: Codable, Hashable { var phase: String; var planet: String; var startWeek: Int; var endWeek: Int }

struct PlanSummary: Codable, Hashable {
    var weeks: Int
    var startDate: String
    var raceDate: String
    var ability: Ability
    var recommendedWeeks: Int
    var totalKm: Double
    var peakLongRunKm: Double
    var peakWeekKm: Double
    var foundationWeeks: Int
    var phases: [PhaseSpan]
    var weekly: [WeekSummary]
    var warnings: [String]
    var paces: Paces?
    var goalTimeSec: Int?
}

struct Plan: Codable, Hashable {
    var id: String
    var createdAt: String
    var startDate: String
    var raceDate: String
    var weeks: Int
    var summary: PlanSummary
    var workouts: [Mission]
}

struct PlanPreview: Codable { var summary: PlanSummary }

struct Achievement: Codable, Hashable, Identifiable {
    var code: String
    var name: String
    var desc: String
    var xp: Int
    var tier: String
    var glyph: String
    var planet: String?
    var unlockedAt: String?
    var id: String { code }
}

struct Rank: Codable, Hashable {
    var index: Int
    var name: String
    var baseName: String
    var threshold: Int
    var nextThreshold: Int?
    var nextName: String?
    var progress: Double
}

struct Heat: Codable, Hashable { var level: String; var acuteKm: Double; var chronicKm: Double; var ratio: Double }

struct XpEvent: Codable, Hashable { var amount: Int; var reason: String; var label: String; var at: String; var ref: String? }

struct PlanetState: Codable, Hashable, Identifiable {
    var code: String; var name: String; var phase: String; var biome: String; var color: String
    var boss: String; var lore: String; var missions: Int; var progress: Double; var status: String
    var start: String?; var end: String?
    var id: String { code }
}

struct Streak: Codable, Hashable { var current: Int; var best: Int }
struct Totals: Codable, Hashable { var km: Double; var runs: Int; var seconds: Double; var longestKm: Double }

struct GameWeek: Codable, Hashable { var start: String; var score: Double; var cleared: Bool; var flawless: Bool; var evaluated: Bool; var missions: Int }
struct RankStep: Codable, Hashable { var threshold: Int; var name: String }

struct GameState: Codable, Hashable {
    var xp: Int
    var rank: Rank
    var legend: Bool
    var streak: Streak
    var weeks: [GameWeek]
    var planets: [PlanetState]
    var achievements: [Achievement]
    var unlockedCodes: [String]
    var totals: Totals
    var heat: Heat
    var recentXp: [XpEvent]
    var ranks: [RankStep]
}

struct Credits: Codable, Hashable { var earned: Int; var spent: Int; var balance: Int }

struct Loadout: Codable, Hashable {
    var hull: String; var engine: String; var paint: String; var droid: String
    var blade: String; var title: String; var titleName: String
}

struct CheckIn: Codable, Hashable {
    var date: String; var sleep: Int; var soreness: Int; var energy: Int; var pain: Bool
    var note: String?; var readiness: Int; var level: String
}

struct Advice: Codable, Hashable { var level: String?; var suggest: String?; var headline: String; var text: String }
struct Recovery: Codable, Hashable { var today: CheckIn?; var advice: Advice; var recent: [CheckIn] }
struct CheckInResponse: Codable { var today: CheckIn?; var advice: Advice; var recent: [CheckIn]; var reward: Reward? }

struct DashPlanet: Codable, Hashable {
    var code: String; var name: String; var biome: String; var color: String
    var boss: String; var bossCode: String; var ally: String; var lore: String
}

struct DashPlan: Codable, Hashable {
    var id: String; var weeks: Int; var weekIndex: Int; var raceDate: String; var raceName: String?
    var daysToRace: Int; var phase: String; var planet: DashPlanet; var warnings: [String]; var paces: Paces?
}

struct DashWeek: Codable, Hashable {
    var start: String; var missions: [Mission]; var kmDone: Double; var kmPlanned: Double
    var score: Double; var runMissions: Int
    var forgePlanned: Int?; var forgeDone: Int?
}

struct DashGame: Codable, Hashable {
    var xp: Int; var rank: Rank; var legend: Bool; var streak: Streak; var heat: Heat
    var totals: Totals; var recentUnlocks: [Achievement]; var recentXp: [XpEvent]
    var achievementsUnlocked: Int; var achievementsTotal: Int
    var unlockedCodes: [String]; var credits: Credits
}

struct Dashboard: Codable, Hashable {
    var today: String
    var plan: DashPlan?
    var todayMissions: [Mission]
    var nextMission: Mission?
    var week: DashWeek
    var game: DashGame
    var loadout: Loadout
    var recovery: Recovery
    var body: BodyCard?
    var sessionSuggestion: SessionSuggestion?
    var focus: String?
    var steps: StepsCard?
    var report: ReportTeaser?
    var weather: WeatherCity?
    var isBodyweightFocus: Bool { focus == "bodyweight" }
}

struct HangarItem: Codable, Hashable, Identifiable {
    var code: String; var category: String; var value: String; var name: String
    var cost: Int; var desc: String; var owned: Bool; var purchased: Bool; var equipped: Bool
    var lockedReason: String?
    var id: String { code }
}

struct Hangar: Codable, Hashable { var credits: Credits; var items: [HangarItem]; var loadout: Loadout }

struct RunSummary: Codable, Hashable, Identifiable {
    var id: String
    var startedAt: String
    var localDate: String
    var distanceKm: Double
    var durationSec: Int
    var source: String
    var rpe: Int?
    var workoutId: String?
    var workoutTitle: String?
    var workoutKind: String?
    var hasRoute: Bool
    var routePreview: String?
}

struct RunList: Codable { var runs: [RunSummary]; var hasMore: Bool }

struct RunDetail: Codable, Hashable, Identifiable {
    var id: String
    var startedAt: String
    var localDate: String
    var distanceKm: Double
    var durationSec: Int
    var source: String
    var rpe: Int?
    var workoutId: String?
    var workoutTitle: String?
    var workoutKind: String?
    var hasRoute: Bool
    var routePreview: String?
    var elapsedSec: Int?
    var notes: String?
    var elevationGainM: Double?
    var avgHr: Double?
    var splits: [Double]
    var route: String?
    var fueled: Bool?
    var createdAt: String
}

struct Reward: Codable, Hashable {
    var xpGained: Int
    var creditsGained: Int
    var xpTotal: Int
    var rankUp: Bool
    var rank: Rank
    var unlocked: [Achievement]
    var streak: Streak
}

struct RunSaveResponse: Codable, Hashable {
    var run: RunDetail
    var reward: Reward?
    var duplicate: Bool
    var missionStatus: String?

    var title: String {
        switch missionStatus {
        case "completed": return "Mission complete"
        case "partial": return "Partial mission"
        default: return "Run logged"
        }
    }
}

struct Best: Codable, Hashable { var runId: String; var date: String; var paceSecPerKm: Double; var estimatedSec: Double }

struct Bests: Codable, Hashable {
    var fiveK: Best?
    var tenK: Best?
    var half: Best?
    var marathon: Best?
    // With .convertFromSnakeCase "5k" stays "5k" and "10k" stays "10k".
    enum CodingKeys: String, CodingKey { case fiveK = "5k", tenK = "10k", half, marathon }
}

struct StatWeek: Codable, Hashable { var start: String; var km: Double; var plannedKm: Double; var runs: Int }
struct RpePoint: Codable, Hashable { var date: String; var rpe: Int; var km: Double }
struct Stats: Codable, Hashable { var weeks: [StatWeek]; var bests: Bests; var rpe: [RpePoint] }

struct SessionInfo: Codable, Hashable, Identifiable {
    var id: String; var current: Bool; var createdAt: String; var lastSeenAt: String
    var userAgent: String?; var ip: String?; var method: String
}
struct SessionList: Codable { var sessions: [SessionInfo] }

struct PasskeyInfo: Codable, Hashable, Identifiable {
    var id: String; var name: String; var createdAt: String; var lastUsedAt: String?; var backedUp: Bool
}
struct PasskeyList: Codable { var passkeys: [PasskeyInfo] }

struct SecurityEvent: Codable, Hashable { var event: String; var at: String; var ip: String?; var userAgent: String? }
struct SecurityLog: Codable { var events: [SecurityEvent] }

struct StorySeen: Codable { var storySeen: [String] }
struct OK: Codable { var ok: Bool? }
struct CalendarLink: Codable { var url: String?; var webcalUrl: String? }

// MARK: Spotify ("ship's radio")

enum SoundtrackSlot: String, Codable, CaseIterable, Identifiable {
    case easy, long, quality, race, power
    var id: String { rawValue }
    var title: String {
        switch self {
        case .easy: return "Patrol runs"
        case .long: return "Boss fights"
        case .quality: return "Quality missions"
        case .race: return "Race day"
        case .power: return "Power song"
        }
    }
    var hint: String {
        switch self {
        case .easy: return "Easy runs, run/walk and shakeouts"
        case .long: return "Long runs — something to settle into"
        case .quality: return "Tempo, intervals, fartlek and hills"
        case .race: return "The final jump — 42.195 km"
        case .power: return "One track to fire when you need a boost"
        }
    }

    static func forKind(_ kind: String?) -> SoundtrackSlot {
        switch kind {
        case "long": return .long
        case "race": return .race
        case "tempo", "intervals", "fartlek", "hills": return .quality
        default: return .easy
        }
    }
}

struct SpotifyItem: Codable, Hashable, Identifiable {
    var uri: String; var name: String; var subtitle: String?; var image: String?
    var id: String { uri }

    /// spotify:playlist:ID → https://open.spotify.com/playlist/ID (opens the Spotify app when installed).
    var openURL: URL {
        let parts = uri.split(separator: ":")
        if parts.count == 3, ["playlist", "album", "track"].contains(parts[1]), parts[2].count == 22,
           parts[2].allSatisfy({ $0.isLetter || $0.isNumber }) {
            return URL(string: "https://open.spotify.com/\(parts[1])/\(parts[2])")!
        }
        return URL(string: "https://open.spotify.com/")!
    }
}

struct SoundtrackSettings: Codable, Hashable {
    var easy: SpotifyItem?
    var long: SpotifyItem?
    var quality: SpotifyItem?
    var race: SpotifyItem?
    var power: SpotifyItem?
    var autoplay: Bool
    var shuffle: Bool

    subscript(slot: SoundtrackSlot) -> SpotifyItem? {
        get {
            switch slot {
            case .easy: return easy
            case .long: return long
            case .quality: return quality
            case .race: return race
            case .power: return power
            }
        }
        set {
            switch slot {
            case .easy: easy = newValue
            case .long: long = newValue
            case .quality: quality = newValue
            case .race: race = newValue
            case .power: power = newValue
            }
        }
    }

    // Always send every slot, including explicit nulls, so clearing a slot works.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(easy, forKey: .easy)
        try c.encode(long, forKey: .long)
        try c.encode(quality, forKey: .quality)
        try c.encode(race, forKey: .race)
        try c.encode(power, forKey: .power)
        try c.encode(autoplay, forKey: .autoplay)
        try c.encode(shuffle, forKey: .shuffle)
    }
}

struct SpotifyStatus: Codable, Hashable {
    var configured: Bool
    var connected: Bool
    var displayName: String?
    var product: String?
    var premium: Bool
    var settings: SoundtrackSettings
}

struct SpotifyItems: Codable { var items: [SpotifyItem] }
struct SpotifyConnect: Codable { var url: String }
struct SpotifyPlayResult: Codable { var ok: Bool; var playing: SpotifyItem? }

struct NowPlaying: Codable, Hashable {
    var active: Bool
    var isPlaying: Bool?
    var device: String?
    var track: String?
    var artists: String?
    var image: String?
    var uri: String?
    var progressMs: Int?
    var durationMs: Int?
}

// MARK: Weight-loss journey

struct BodySettings: Codable, Hashable {
    var enabled: Bool
    var display: String          // numbers | trend
    var heightCm: Double?
    var birthYear: Int?
    var sex: String?             // female | male
    var goalWeightKg: Double?
    var goalRateKgWeek: Double?
    var showNumbers: Bool { display != "trend" }
}

struct BodyPoint: Codable, Hashable { var date: String; var weightKg: Double; var trendKg: Double }
struct BodyEntry: Codable, Hashable, Identifiable { var id: String; var date: String; var weightKg: Double; var waistCm: Double?; var source: String }
struct LatestWeighIn: Codable, Hashable { var date: String; var weightKg: Double }

struct BodyGoal: Codable, Hashable {
    var weightKg: Double
    var rateKgWeek: Double
    var toGoKg: Double
    var reached: Bool
    var projectedDate: String?
    var setOn: String?
}

struct Fuel: Codable, Hashable {
    var date: String
    var dayType: String          // boss | load | quality | easy | strength | rest
    var headline: String
    var missionTitle: String?
    var phase: String?
    var maintenanceKcal: Int
    var exerciseKcal: Int
    var deficitKcal: Int
    var targetKcal: Int
    var proteinG: Int
    var carbsG: [Int]
    var deficitPaused: String?
    var precise: Bool
    var tips: [String]
    var isFuelDay: Bool { deficitKcal == 0 }
}

struct BodyState: Codable, Hashable {
    var settings: BodySettings
    var latest: LatestWeighIn?
    var trendKg: Double?
    var weeklyRateKg: Double?
    var bmi: Double?
    var healthyMinKg: Double?
    var maxRateKgWeek: Double
    var goal: BodyGoal?
    var warnings: [String]
    var stale: Bool
    var points: [BodyPoint]
    var entries: [BodyEntry]
    var fuel: Fuel?
}

struct BodyCard: Codable, Hashable {
    var settings: BodySettings
    var latest: LatestWeighIn?
    var trendKg: Double?
    var weeklyRateKg: Double?
    var goal: BodyGoal?
    var warnings: [String]
    var stale: Bool
    var fuel: Fuel?
    var points: [BodyPoint]
}

struct WeighInResponse: Codable { var body: BodyState; var reward: Reward? }
struct BodyImportResponse: Codable { var imported: Int; var body: BodyState; var reward: Reward? }

struct RoutineExercise: Codable, Hashable, Identifiable { var code: String; var name: String; var cue: String; var id: String { code } }

struct RoutineInfo: Codable, Hashable, Identifiable {
    var code: String
    var kind: String             // strength | mobility
    var name: String
    var summary: String
    var leader: String
    var level: Int?
    var minutes: Int
    var exercises: [RoutineExercise]
    // Forge sessions only
    var program: String?
    var short: String?
    var rounds: Int?
    var workSec: Int?
    var restSec: Int?
    var blockWeek: Int?
    var moves: [ForgeMove]?
    var id: String { code }
    var isForge: Bool { program == "forge" }
}

struct ForgeMove: Codable, Hashable { var pattern: String; var level: Int; var code: String; var name: String; var cue: String }

/// The neighbouring rung on a movement ladder, offered as an easier / harder swap mid-session.
struct StepVariant: Codable, Hashable { var level: Int; var exercise: String; var name: String; var cue: String; var perSide: Bool? }

struct RoutineStep: Codable, Hashable {
    var type: String             // work | rest | hold | transition | warmup | cooldown
    var exercise: String
    var name: String
    var cue: String
    var seconds: Int
    var side: String?
    var round: Int
    var rounds: Int
    // Forge work steps
    var pattern: String?
    var level: Int?
    var offset: Int?
    var easier: StepVariant?
    var harder: StepVariant?
}

struct RoutineList: Codable { var level: Int; var routines: [RoutineInfo] }
struct RoutineDetail: Codable { var routine: RoutineInfo; var steps: [RoutineStep] }
struct SessionSuggestion: Codable, Hashable { var routine: RoutineInfo; var workoutId: String?; var reason: String }

struct TrainingSessionInfo: Codable, Hashable, Identifiable {
    var id: String
    var kind: String
    var routine: String
    var routineName: String
    var level: Int
    var startedAt: String
    var localDate: String
    var durationSec: Int
    var rpe: Int?
    var workoutId: String?
}

struct SessionCounts: Codable, Hashable { var strength: Int; var mobility: Int; var forge: Int? }
struct TrainingSessionList: Codable { var sessions: [TrainingSessionInfo]; var counts: SessionCounts; var level: Int }
struct SessionSaveResponse: Codable { var session: TrainingSessionInfo; var reward: Reward?; var duplicate: Bool }


// MARK: The Forge (bodyweight-first program)

struct LadderRung: Codable, Hashable, Identifiable {
    var code: String; var name: String; var cue: String; var perSide: Bool?; var jump: Bool?; var level: Int
    var id: Int { level }
}

struct ForgeExercise: Codable, Hashable { var code: String; var name: String; var cue: String; var perSide: Bool? }

struct ForgeLevel: Codable, Hashable, Identifiable {
    var pattern: String; var name: String; var level: Int; var exercise: ForgeExercise; var ladder: [LadderRung]
    var id: String { pattern }
}

struct ForgeSettings: Codable, Hashable { var days: Int; var runs: Int; var minutes: Int; var jumps: Bool }
struct ForgeOptions: Codable, Hashable { var days: [Int]; var runs: [Int]; var minutes: [Int]; var maxWeekly: Int }
struct ForgeMarathon: Codable, Hashable { var raceDate: String?; var weeksToRace: Int; var canSwitchBack: Bool; var minWeeks: Int }
struct ForgeBlock: Codable, Hashable { var number: Int; var week: Int; var weeks: Int; var start: String; var workSec: Int; var restSec: Int }

struct ForgeStation: Codable, Hashable {
    var code: String; var name: String; var biome: String; var color: String; var lore: String
    var ally: String; var boss: String; var bossCode: String; var phase: String
}

struct ForgeWeek: Codable, Hashable { var start: String; var missions: [Mission]; var sessionsPlanned: Int; var sessionsDone: Int }
struct ForgeCounts: Codable, Hashable { var sessions: Int; var trials: Int }

struct TrialProtocolStep: Codable, Hashable { var type: String; var test: String?; var name: String; var seconds: Int?; var cue: String }
struct PushupVariant: Codable, Hashable, Identifiable { var code: String; var name: String; var id: String { code } }
struct TrialProtocol: Codable, Hashable { var steps: [TrialProtocolStep]; var stepTestBpm: Int; var pushupVariants: [PushupVariant] }

struct TrialRecord: Codable, Hashable, Identifiable {
    var id: String
    var date: String
    var startedAt: String
    var pushupVariant: String
    var pushups: Int
    var squats: Int
    var plankSec: Int
    var recoveryHr: Int?
    var baseline: Bool
    var levelsBefore: [String: Int]
    var levelsAfter: [String: Int]
    var workoutId: String?
}

/// A Forge mission with its session laid out (the next session card).
struct MissionWithRoutine: Codable, Hashable {
    var mission: Mission
    var routine: RoutineInfo?
    private enum Keys: String, CodingKey { case routine }
    init(from decoder: Decoder) throws {
        mission = try Mission(from: decoder)
        routine = try decoder.container(keyedBy: Keys.self).decodeIfPresent(RoutineInfo.self, forKey: .routine)
    }
    func encode(to encoder: Encoder) throws {
        try mission.encode(to: encoder)
        var c = encoder.container(keyedBy: Keys.self)
        try c.encodeIfPresent(routine, forKey: .routine)
    }
}

struct ForgeState: Codable, Hashable {
    var today: String
    var focus: String
    var coach: String
    var station: ForgeStation
    var hasPlan: Bool
    var settings: ForgeSettings
    var options: ForgeOptions
    var marathon: ForgeMarathon
    var block: ForgeBlock?
    var levels: [ForgeLevel]
    var nextSession: MissionWithRoutine?
    var nextTrial: Mission?
    var week: ForgeWeek
    var routines: [RoutineInfo]
    var trials: [TrialRecord]
    var counts: ForgeCounts
    var trialProtocol: TrialProtocol
    var isBodyweight: Bool { focus == "bodyweight" }
}

struct ForgeLevelsResponse: Codable { var levels: [ForgeLevel] }
struct TrialChange: Codable, Hashable, Identifiable {
    var pattern: String; var name: String; var before: Int; var after: Int; var exercise: String
    var id: String { pattern }
}
struct TrialResult: Codable, Hashable {
    var trial: TrialRecord; var levels: [ForgeLevel]; var changes: [TrialChange]; var reward: Reward?; var duplicate: Bool
}

// MARK: Daily steps

struct StepDay: Codable, Hashable, Identifiable {
    var date: String; var steps: Int; var goal: Int?; var hit: Bool; var source: String
    var id: String { date }
}
struct StepsToday: Codable, Hashable { var date: String; var steps: Int?; var goal: Int?; var hit: Bool; var source: String? }
struct StepsWeek: Codable, Hashable { var start: String; var total: Int; var hits: Int; var daysLogged: Int }
struct StepsLimits: Codable, Hashable { var min: Int; var max: Int }

struct StepsState: Codable, Hashable {
    var goal: Int?
    var auto: Bool
    var nextReview: String?
    var limits: StepsLimits
    var today: StepsToday
    var days: [StepDay]
    var week: StepsWeek
    var average7: Int?
    var streak: Streak
    var total: Int
    var reward: Reward?
}

/// The command-deck slice of the steps state.
struct StepsCard: Codable, Hashable {
    var goal: Int?
    var auto: Bool
    var today: StepsToday
    var week: StepsWeek
    var streak: Streak
    var average7: Int?
}


// MARK: Weekly mission report

struct ReportTeaser: Codable, Hashable { var start: String; var end: String; var headline: String; var speaker: String; var seen: Bool }

struct ReportMissionBrief: Codable, Hashable {
    var id: String; var date: String; var kind: String; var title: String; var targetDistanceKm: Double?; var weekday: String
}

struct WeeklyReport: Codable, Hashable {
    struct Sector: Codable, Hashable { var score: Double?; var missions: Int; var cleared: Bool; var flawless: Bool }
    struct Runs: Codable, Hashable {
        var planned: Int; var completed: Int; var partial: Int; var missed: Int; var logged: Int
        var km: Double; var kmPlanned: Double; var seconds: Int; var longestKm: Double
    }
    struct Forge: Codable, Hashable { var planned: Int; var done: Int; var missed: Int }
    struct Trial: Codable, Hashable {
        var date: String; var baseline: Bool; var pushupVariant: String; var pushups: Int; var squats: Int; var plankSec: Int
    }
    struct Sessions: Codable, Hashable { var strength: Int; var mobility: Int; var minutes: Int }
    struct Steps: Codable, Hashable { var days: Int; var total: Int; var average: Int; var onGoal: Int; var goal: Int? }
    struct Body: Codable, Hashable { var weighIns: Int; var direction: String?; var changeKg: Double? }
    struct MedBay: Codable, Hashable { var checkins: Int; var readiness: Int?; var redDays: Int }
    struct Badge: Codable, Hashable, Identifiable {
        var code: String; var name: String; var desc: String; var tier: String; var glyph: String
        var id: String { code }
    }
    struct NextWeek: Codable, Hashable {
        var start: String; var missions: Int; var runs: Int; var kmPlanned: Double; var forge: Int; var trial: Bool
        var first: ReportMissionBrief?; var key: ReportMissionBrief?
    }

    var start: String
    var end: String
    var complete: Bool
    var prevStart: String?
    var nextStart: String?
    var focus: String
    var speaker: String
    var headline: String
    var sector: Sector
    var runs: Runs
    var forge: Forge
    var trials: [Trial]
    var trialPlanned: Bool
    var sessions: Sessions
    var steps: Steps?
    var body: Body?
    var medbay: MedBay
    var xp: Int
    var badges: [Badge]
    var missed: Int
    var nextWeek: NextWeek
    var seen: Bool
    var lines: [String]
}

struct ReportResponse: Codable { var report: WeeklyReport?; var firstReportOn: String? }
struct ReportSeen: Codable { var seen: String }

// MARK: Heat-aware run timing

struct WeatherCity: Codable, Hashable { var name: String }
struct WeatherPlace: Codable, Hashable, Identifiable {
    var name: String; var region: String; var label: String; var lat: Double; var lon: Double; var countryCode: String
    var id: String { "\(lat),\(lon)" }
}
struct WeatherPlaces: Codable { var places: [WeatherPlace] }
struct WeatherLocation: Codable, Hashable { var name: String; var lat: Double; var lon: Double }
struct WeatherLocationResponse: Codable { var location: WeatherLocation? }
struct WeatherHour: Codable, Hashable, Identifiable {
    var hour: Int; var temp: Double; var feels: Double; var humidity: Int?; var uv: Double?
    var id: Int { hour }
}
struct WeatherDay: Codable, Hashable { var date: String; var sunrise: String; var sunset: String; var hours: [WeatherHour] }
struct WeatherWindow: Codable, Hashable {
    var start: String; var end: String; var startHour: Int; var feelsMax: Double; var tempMax: Double; var uvMax: Double
    var humidityMax: Int; var dark: Bool
}
struct WeatherAdvice: Codable, Hashable {
    struct MissionRef: Codable, Hashable { var id: String; var title: String; var kind: String }
    struct Peak: Codable, Hashable { var hour: Int; var feels: Double }
    var date: String
    var isToday: Bool
    var mission: MissionRef?
    var minutes: Int
    var level: String
    var window: WeatherWindow
    var peak: Peak
    var sunrise: String
    var sunset: String
    var tips: [String]
}
struct Attribution: Codable, Hashable { var name: String; var url: String }
struct Weather: Codable, Hashable {
    var location: WeatherLocation?
    var timezone: String?
    var now: String?
    var days: [WeatherDay]
    var advice: WeatherAdvice?
    var attribution: Attribution
}

enum HeatBand {
    /// Feels-like bands, matching the server: comfortable, warm, hot, dangerous.
    static func level(_ feels: Double) -> String {
        feels < 24 ? "ok" : feels < 28 ? "warm" : feels < 32 ? "hot" : "danger"
    }

    static func label(_ level: String) -> String {
        switch level {
        case "ok": return "Comfortable"
        case "warm": return "Warm"
        case "hot": return "Hot"
        default: return "Dangerous heat"
        }
    }
}
