export type Units = "km" | "mi";
export type BladeColor = "cyan" | "emerald" | "violet" | "amber" | "crimson" | "solar" | "nebula" | "frost";
export interface ShipLoadout { hull: string; engine: string; paint: string }
export type Ability = "couch" | "returning" | "base" | "trained";

export interface Profile {
  units: Units;
  blade_color: BladeColor;
  ability: Ability;
  days_per_week: number;
  long_run_day: number;
  race_date: string | null;
  race_name: string | null;
  goal_time_sec: number | null;
  recent_5k_sec: number | null;
  timezone: string;
  reminder_time: string;
  onboarded: boolean;
  intro_seen: boolean;
  droid_skin: string;
  title: string;
  ship: ShipLoadout;
  story_seen: string[];
  body_enabled: boolean;
  body_display: "numbers" | "trend";
  training_focus: TrainingFocus;
  weather_city?: string | null;
}

export type TrainingFocus = "marathon" | "bodyweight";

export interface User {
  id: string;
  email: string;
  display_name: string;
  created_at: string;
  has_password: boolean;
  passkey_count: number;
  calendar_enabled: boolean;
  profile: Profile;
}

export type MissionKind =
  | "runwalk" | "easy" | "strides" | "long" | "tempo" | "intervals" | "fartlek" | "hills" | "shakeout" | "race" | "strength"
  | "trial";

export type MissionStatus =
  | "completed" | "partial" | "attempted" | "done" | "skipped" | "missed" | "today" | "upcoming";

export interface Segment { kind: string; sec: number }
export interface Structure {
  type?: "intervals" | "tempo" | "forge" | "trial";
  routine?: string;
  block?: number;
  block_week?: number;
  baseline?: boolean;
  zone?: string;
  warmup_sec?: number;
  cooldown_sec?: number;
  reps?: number;
  segments?: Segment[];
  warmup_km?: number;
  main_km?: number;
  cooldown_km?: number;
  mp_km?: number;
}

export interface Mission {
  id: string;
  date: string;
  week_index: number;
  phase: string;
  planet: string;
  kind: MissionKind;
  title: string;
  briefing: string;
  instructions: string;
  intensity: string;
  target_distance_km: number | null;
  target_duration_sec: number | null;
  structure: Structure | null;
  status: MissionStatus;
  xp: number;
  run: { id: string; distance_km: number; duration_sec: number } | null;
}

export interface Paces {
  easy: [number, number];
  long: [number, number];
  marathon: number;
  tempo: [number, number];
  interval: [number, number];
  projected_marathon_sec: number;
}

export interface WeekSummary { week: number; phase: string; planet: string; start: string; km: number; long_run_km: number; cutback: boolean }
export interface PhaseSpan { phase: string; planet: string; start_week: number; end_week: number }

export interface PlanSummary {
  weeks: number;
  start_date: string;
  race_date: string;
  ability: Ability;
  recommended_weeks: number;
  total_km: number;
  peak_long_run_km: number;
  peak_week_km: number;
  foundation_weeks: number;
  phases: PhaseSpan[];
  weekly: WeekSummary[];
  warnings: string[];
  focus?: TrainingFocus;
  paces: Paces | null;
  goal_time_sec: number | null;
}

export interface Plan {
  id: string;
  created_at: string;
  start_date: string;
  race_date: string;
  weeks: number;
  params: PlanInput;
  summary: PlanSummary;
  workouts: Mission[];
}

export interface PlanInput {
  race_date: string;
  race_name?: string | null;
  ability: Ability;
  days_per_week: number;
  long_run_day: number;
  recent_5k_sec?: number | null;
  goal_time_sec?: number | null;
  strength?: boolean;
}

export interface Achievement {
  code: string;
  name: string;
  desc: string;
  xp: number;
  tier: "bronze" | "silver" | "gold" | "legendary";
  glyph: string;
  planet?: string;
  unlocked_at: string | null;
}

export interface Rank {
  index: number;
  name: string;
  base_name: string;
  threshold: number;
  next_threshold: number | null;
  next_name: string | null;
  progress: number;
}

export interface Heat { level: "cool" | "optimal" | "warm" | "hot" | "cooling"; acute_km: number; chronic_km: number; ratio: number }

export interface XpEvent { amount: number; reason: string; label: string; at: string; ref: string | null }

export interface PlanetState {
  code: string; name: string; phase: string; biome: string; color: string; boss: string; lore: string;
  missions: number; progress: number; status: "locked" | "active" | "liberated" | "visited" | "bypassed";
  start: string | null; end: string | null;
}

export interface GameState {
  xp: number;
  rank: Rank;
  legend: boolean;
  streak: { current: number; best: number };
  weeks: { start: string; score: number; cleared: boolean; flawless: boolean; evaluated: boolean; missions: number }[];
  planets: PlanetState[];
  achievements: Achievement[];
  unlocked_codes: string[];
  totals: { km: number; runs: number; seconds: number; longest_km: number };
  heat: Heat;
  recent_xp: XpEvent[];
  ranks: { threshold: number; name: string }[];
}

export interface Dashboard {
  today: string;
  plan: null | {
    id: string; weeks: number; week_index: number; race_date: string; race_name: string | null; days_to_race: number;
    phase: string;
    planet: { code: string; name: string; biome: string; color: string; boss: string; boss_code: string; ally: string; lore: string };
    warnings: string[]; paces: Paces | null;
  };
  today_missions: Mission[];
  next_mission: Mission | null;
  week: {
    start: string; missions: Mission[]; km_done: number; km_planned: number; score: number; run_missions: number;
    forge_planned: number; forge_done: number;
  };
  focus: TrainingFocus;
  steps: StepsCard | null;
  game: {
    xp: number; rank: Rank; legend: boolean; streak: { current: number; best: number }; heat: Heat;
    totals: GameState["totals"]; recent_unlocks: Achievement[]; recent_xp: XpEvent[];
    achievements_unlocked: number; achievements_total: number;
    unlocked_codes: string[]; credits: Credits;
  };
  loadout: Loadout;
  recovery: Recovery;
  body: BodyCard | null;
  session_suggestion: SessionSuggestion | null;
  report: ReportTeaser | null;
  weather: { name: string } | null;
}

export interface Credits { earned: number; spent: number; balance: number }
export interface Loadout { hull: string; engine: string; paint: string; droid: string; blade: string; title: string; title_name: string }

export interface CheckIn {
  date: string; sleep: number; soreness: number; energy: number; pain: boolean; note: string | null;
  readiness: number; level: "green" | "amber" | "red";
}
export interface Advice { level: "green" | "amber" | "red" | null; suggest: "go" | "go-easy" | "easy" | "rest" | null; headline: string; text: string }
export interface Recovery { today: CheckIn | null; advice: Advice; recent: CheckIn[] }

export interface HangarItem {
  code: string; category: "hull" | "engine" | "paint" | "droid" | "blade" | "title"; value: string; name: string;
  cost: number; desc: string; owned: boolean; purchased: boolean; equipped: boolean; locked_reason: string | null;
}
export interface Hangar { credits: Credits; items: HangarItem[]; loadout: Loadout }

export interface RunSummary {
  id: string;
  started_at: string;
  local_date: string;
  distance_km: number;
  duration_sec: number;
  source: "manual" | "gps" | "gpx";
  rpe: number | null;
  workout_id: string | null;
  workout_title: string | null;
  workout_kind: MissionKind | null;
  has_route: boolean;
  route_preview: string | null;
}

export interface RunDetail extends RunSummary {
  elapsed_sec: number | null;
  notes: string | null;
  elevation_gain_m: number | null;
  avg_hr: number | null;
  splits: number[];
  route: string | null;
  fueled: boolean | null;
  created_at: string;
}

export interface Reward {
  xp_gained: number;
  credits_gained: number;
  xp_total: number;
  rank_up: boolean;
  rank: Rank;
  unlocked: Achievement[];
  streak: { current: number; best: number };
}

export interface RunSaveResponse {
  run: RunDetail;
  reward: Reward | null;
  duplicate: boolean;
  mission_status: "completed" | "partial" | "attempted" | null;
}

export function rewardTitle(status: RunSaveResponse["mission_status"]): string {
  return status === "completed" ? "Mission complete" : status === "partial" ? "Partial mission" : "Run logged";
}

export interface Stats {
  weeks: { start: string; km: number; planned_km: number; runs: number }[];
  bests: Record<"5k" | "10k" | "half" | "marathon", null | { run_id: string; date: string; pace_sec_per_km: number; estimated_sec: number }>;
  rpe: { date: string; rpe: number; km: number }[];
}

export interface SessionInfo { id: string; current: boolean; created_at: string; last_seen_at: string; user_agent: string | null; ip: string | null; method: string }
export interface PasskeyInfo { id: string; name: string; created_at: string; last_used_at: string | null; backed_up: boolean }

/* ------------------------------------------------------------------ weight-loss journey */

export interface BodySettings {
  enabled: boolean;
  display: "numbers" | "trend";
  height_cm: number | null;
  birth_year: number | null;
  sex: "female" | "male" | null;
  goal_weight_kg: number | null;
  goal_rate_kg_week: number | null;
}
export interface BodyPoint { date: string; weight_kg: number; trend_kg: number }
export interface BodyEntry { id: string; date: string; weight_kg: number; waist_cm: number | null; source: "manual" | "health" }
export interface BodyGoal {
  weight_kg: number; rate_kg_week: number; to_go_kg: number; reached: boolean;
  projected_date: string | null; set_on: string | null;
}
export type DayType = "boss" | "load" | "quality" | "easy" | "strength" | "rest";
export interface Fuel {
  date: string; day_type: DayType; headline: string; mission_title: string | null; phase: string | null;
  maintenance_kcal: number; exercise_kcal: number; deficit_kcal: number; target_kcal: number;
  protein_g: number; carbs_g: [number, number]; deficit_paused: string | null; precise: boolean; tips: string[];
}
export interface BodyState {
  settings: BodySettings;
  latest: { date: string; weight_kg: number } | null;
  trend_kg: number | null;
  weekly_rate_kg: number | null;
  bmi: number | null;
  healthy_min_kg: number | null;
  max_rate_kg_week: number;
  goal: BodyGoal | null;
  warnings: string[];
  stale: boolean;
  points: BodyPoint[];
  entries: BodyEntry[];
  fuel: Fuel | null;
}
export type BodyCard = Pick<BodyState, "settings" | "latest" | "trend_kg" | "weekly_rate_kg" | "goal" | "warnings" | "stale" | "fuel" | "points">;

export interface RoutineInfo {
  code: string; kind: "strength" | "mobility"; name: string; summary: string; leader: string;
  level: number | null; minutes: number; exercises: { code: string; name: string; cue: string }[];
  program?: "forge";
  short?: string;
  rounds?: number;
  work_sec?: number;
  rest_sec?: number;
  block_week?: number;
  moves?: { pattern: Pattern; level: number; code: string; name: string; cue: string }[];
}
export interface StepVariant { level: number; exercise: string; name: string; cue: string; per_side: boolean }
export interface RoutineStep {
  type: "work" | "rest" | "hold" | "transition" | "warmup" | "cooldown"; exercise: string; name: string; cue: string;
  seconds: number; side: "left" | "right" | null; round: number; rounds: number;
  pattern?: Pattern; level?: number; offset?: number; easier?: StepVariant | null; harder?: StepVariant | null;
}
export interface SessionSuggestion { routine: RoutineInfo; workout_id: string | null; reason: string }
export interface TrainingSessionInfo {
  id: string; kind: "strength" | "mobility"; routine: string; routine_name: string; level: number;
  started_at: string; local_date: string; duration_sec: number; rpe: number | null; workout_id: string | null;
  program?: "forge" | "classic";
}

/* ------------------------------------------------------------------ the Forge */

export type Pattern = "squat" | "lunge" | "hinge" | "push" | "pull" | "core" | "side" | "calf";
export interface LadderRung { code: string; name: string; cue: string; per_side: boolean; jump: boolean; level: number }
export interface ForgeLevel {
  pattern: Pattern; name: string; level: number;
  exercise: { code: string; name: string; cue: string; per_side: boolean };
  ladder: LadderRung[];
}
export interface ForgeSettings { days: number; runs: number; minutes: 20 | 30 | 40; jumps: boolean }
export interface TrialRecord {
  id: string; date: string; started_at: string; pushup_variant: PushupVariant; pushups: number; squats: number;
  plank_sec: number; recovery_hr: number | null; baseline: boolean;
  levels_before: Partial<Record<Pattern, number>>; levels_after: Partial<Record<Pattern, number>>; workout_id: string | null;
}
export type PushupVariant = "wall" | "incline" | "knee" | "full";
export interface TrialProtocolStep { type: "warmup" | "test" | "rest"; test: "pushups" | "squats" | "plank" | "step" | "pulse" | null; name: string; seconds: number | null; cue: string }
export interface ForgeState {
  today: string;
  focus: TrainingFocus;
  coach: string;
  station: { code: string; name: string; biome: string; color: string; lore: string };
  has_plan: boolean;
  settings: ForgeSettings;
  options: { days: number[]; runs: number[]; minutes: number[]; max_weekly: number };
  marathon: { race_date: string | null; weeks_to_race: number; can_switch_back: boolean; min_weeks: number };
  block: null | { number: number; week: number; weeks: number; start: string; work_sec: number; rest_sec: number };
  levels: ForgeLevel[];
  next_session: (Mission & { routine: RoutineInfo }) | null;
  next_trial: Mission | null;
  week: { start: string; missions: Mission[]; sessions_planned: number; sessions_done: number };
  routines: RoutineInfo[];
  trials: TrialRecord[];
  counts: { sessions: number; trials: number };
  trial_protocol: { steps: TrialProtocolStep[]; step_test_bpm: number; pushup_variants: { code: PushupVariant; name: string }[] };
}
export interface TrialResult {
  trial: TrialRecord; levels: ForgeLevel[]; reward: Reward | null; duplicate: boolean;
  changes: { pattern: Pattern; name: string; before: number; after: number; exercise: string }[];
}

/* ------------------------------------------------------------------ daily steps */

export interface StepDay { date: string; steps: number; goal: number | null; hit: boolean; source: "manual" | "health" }
export interface StepsState {
  goal: number | null; auto: boolean; next_review: string | null; limits: { min: number; max: number };
  today: { date: string; steps: number | null; goal: number | null; hit: boolean; source: "manual" | "health" | null };
  days: StepDay[];
  week: { start: string; total: number; hits: number; days_logged: number };
  average_7: number | null;
  streak: { current: number; best: number };
  total: number;
}
export type StepsCard = Pick<StepsState, "goal" | "auto" | "today" | "week" | "streak" | "average_7">;

/* ------------------------------------------------------------------ weekly report */

export interface ReportTeaser { start: string; end: string; headline: string; speaker: string; seen: boolean }

export interface ReportMissionBrief {
  id: string; date: string; kind: MissionKind; title: string; target_distance_km: number | null; weekday: string;
}

export interface WeeklyReport {
  start: string; end: string; complete: boolean; prev_start: string | null; next_start: string | null;
  focus: TrainingFocus; speaker: string; headline: string;
  sector: { score: number | null; missions: number; cleared: boolean; flawless: boolean };
  runs: {
    planned: number; completed: number; partial: number; missed: number; logged: number;
    km: number; km_planned: number; seconds: number; longest_km: number;
  };
  forge: { planned: number; done: number; missed: number };
  strength_missions: { planned: number; done: number };
  trials: { date: string; baseline: boolean; pushup_variant: string; pushups: number; squats: number; plank_sec: number }[];
  trial_planned: boolean;
  sessions: { strength: number; mobility: number; minutes: number };
  steps: { days: number; total: number; average: number; on_goal: number; goal: number | null } | null;
  body: { weigh_ins: number; direction: "down" | "up" | "flat" | null; change_kg: number | null } | null;
  medbay: { checkins: number; readiness: number | null; red_days: number };
  xp: number;
  badges: Pick<Achievement, "code" | "name" | "desc" | "tier" | "glyph">[];
  missed: number;
  next_week: {
    start: string; missions: number; runs: number; km_planned: number; forge: number; trial: boolean;
    first: ReportMissionBrief | null; key: ReportMissionBrief | null;
  };
  seen: boolean;
  lines: string[];
}

/* ------------------------------------------------------------------ heat-aware timing */

export interface WeatherPlace { name: string; region: string; label: string; lat: number; lon: number; country_code: string }
export interface WeatherLocation { name: string; lat: number; lon: number }
export interface WeatherHour { hour: number; temp: number; feels: number; humidity: number | null; uv: number | null }
export interface WeatherDay { date: string; sunrise: string; sunset: string; hours: WeatherHour[] }
export type HeatLevel = "ok" | "warm" | "hot" | "danger";
export interface WeatherAdvice {
  date: string; is_today: boolean; mission: { id: string; title: string; kind: MissionKind } | null; minutes: number;
  level: HeatLevel;
  window: {
    start: string; end: string; start_hour: number; feels_max: number; temp_max: number; uv_max: number;
    humidity_max: number; dark: boolean;
  };
  peak: { hour: number; feels: number }; sunrise: string; sunset: string; tips: string[];
}
export interface Attribution { name: string; url: string }
export interface Weather {
  location: WeatherLocation | null; timezone?: string; now?: string; days: WeatherDay[];
  advice: WeatherAdvice | null; attribution: Attribution;
}
