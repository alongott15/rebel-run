"""Game world definitions: planets (training phases), ranks, achievements and
mission briefings. All names are original to Rebel Run."""

from __future__ import annotations

import hashlib

PHASES = ["foundation", "base", "build", "peak", "taper", "race"]

PLANETS = [
    {
        "code": "dunerra",
        "phase": "foundation",
        "name": "Dunerra",
        "biome": "Desert homeworld",
        "color": "#f2b25c",
        "ally": "sabo",
        "boss_code": "grusk",
        "boss": "Sandlord Grusk",
        "lore": (
            "A sun-scorched outpost squeezed by Sandlord Grusk's tax patrols. Old courier Sabo Renn teaches "
            "recruits to cross the dunes in bursts — run, walk, repeat — until your legs remember what they were built for."
        ),
    },
    {
        "code": "glacivar",
        "phase": "base",
        "name": "Glacivar",
        "biome": "Ice world",
        "color": "#8fdcff",
        "ally": "kiri",
        "boss_code": "ysolde",
        "boss": "Frost Marshal Ysolde",
        "lore": (
            "The Dominion's frozen garrison. Scout Kiri Vos knows the secret of the ice: slow, steady "
            "kilometres forge an engine the cold can't stop."
        ),
    },
    {
        "code": "verdalis",
        "phase": "build",
        "name": "Verdalis",
        "biome": "Forest moon",
        "color": "#6be08a",
        "ally": "tamsin",
        "boss_code": "warden9",
        "boss": "Warden-9",
        "lore": (
            "A forest moon hunted by the Dominion droid Warden-9. Ranger Tamsin Oak leads you up the "
            "ridgelines — longer missions, the first tempo runs, and the galaxy starts to notice you."
        ),
    },
    {
        "code": "pyrrhos",
        "phase": "peak",
        "name": "Pyrrhos",
        "biome": "Lava world",
        "color": "#ff7a45",
        "ally": "dax",
        "boss_code": "vorrhal",
        "boss": "Admiral Vorrhal",
        "lore": (
            "Admiral Vorrhal's magma foundries. Defector pilot Dax Ember knows every lava tunnel — this is "
            "where the 30-kilometre boss fights are won. Fuel well, sleep well, respect the fire."
        ),
    },
    {
        "code": "nimbara",
        "phase": "taper",
        "name": "Nimbara",
        "biome": "Cloud city",
        "color": "#e7b8ff",
        "ally": "seraphine",
        "boss_code": "tempest",
        "boss": "The Tempest Engine",
        "lore": (
            "A cloud city hidden from the Dominion. Baroness Seraphine Aerin insists you rest: less volume, "
            "sharp legs, reactor charging to full while the Tempest Engine prowls the storms below."
        ),
    },
    {
        "code": "aurelia",
        "phase": "race",
        "name": "Aurelia Prime",
        "biome": "Dominion capital",
        "color": "#ffd95a",
        "ally": "vela",
        "boss_code": "vane",
        "boss": "Regent Vane",
        "lore": (
            "The capital of the Dominion of Stillness. Regent Vane's Wall rises at kilometre 32 — "
            "42.195 kilometres stand between you and a free galaxy."
        ),
    },
]
PLANET_BY_PHASE = {p["phase"]: p for p in PLANETS}

RANKS = [
    (0, "Cadet"),
    (400, "Scout"),
    (1200, "Pilot"),
    (2500, "Pathfinder"),
    (4500, "Ranger"),
    (7000, "Knight"),
    (10500, "Commander"),
    (15000, "Vanguard"),
    (20500, "Master"),
    (27000, "Grandmaster"),
]
LEGEND_RANK = "Legend of the Long Run"

# XP awarded for completing a mission of each kind.
MISSION_XP = {
    "runwalk": 50,
    "easy": 50,
    "strides": 60,
    "long": 100,
    "tempo": 75,
    "intervals": 75,
    "fartlek": 75,
    "hills": 75,
    "shakeout": 30,
    "race": 1000,
    "strength": 30,
    "trial": 100,
}
# Not running: strength missions (classic and Forge sessions) and Forge fitness trials.
NON_RUN_KINDS = {"strength", "trial"}
RUN_KINDS = set(MISSION_XP) - NON_RUN_KINDS
FORGE_SESSION_XP = 60
QUALITY_KINDS = {"tempo", "intervals", "fartlek", "hills"}

XP_PER_KM = 10
CHECKIN_XP = 10
# Weight-loss journey: rewards follow habits (weighing in, strength and mobility), never kilos lost.
WEIGH_IN_XP = 5
WEIGH_IN_XP_PER_WEEK = 3
SESSION_XP = {"strength": 30, "mobility": 15}
STEP_GOAL_XP = 5
STEP_GOAL_XP_PER_WEEK = 5
WEEK_CLEARED_XP = 150
WEEK_FLAWLESS_XP = 250

# code, name, description, xp, tier, glyph
ACHIEVEMENTS: list[dict] = [
    {"code": "first_steps", "name": "First Steps", "desc": "Log your very first run.", "xp": 100, "tier": "bronze", "glyph": "boot"},
    {"code": "holo_cartographer", "name": "Holo-Cartographer", "desc": "Record a run with live GPS.", "xp": 100, "tier": "bronze", "glyph": "map"},
    {"code": "dawn_patrol", "name": "Dawn Patrol", "desc": "Start a run before 07:00.", "xp": 100, "tier": "bronze", "glyph": "sunrise"},
    {"code": "night_shift", "name": "Night Shift", "desc": "Start a run after 20:00.", "xp": 100, "tier": "bronze", "glyph": "moon"},
    {"code": "hyperspace_jump", "name": "Hyperspace Jump", "desc": "Run 30 minutes without a walk break.", "xp": 200, "tier": "silver", "glyph": "warp"},
    {"code": "comeback", "name": "Comeback Pilot", "desc": "Return to running after 10+ days away. Every comeback counts.", "xp": 150, "tier": "bronze", "glyph": "return"},
    {"code": "holo_5k", "name": "5K Holo-Badge", "desc": "Complete a single run of 5 km.", "xp": 150, "tier": "bronze", "glyph": "5k"},
    {"code": "holo_10k", "name": "10K Starfighter", "desc": "Complete a single run of 10 km.", "xp": 250, "tier": "silver", "glyph": "10k"},
    {"code": "half_galaxy", "name": "Half the Galaxy", "desc": "Complete a half-marathon distance (21.1 km).", "xp": 500, "tier": "gold", "glyph": "half"},
    {"code": "wall_30k", "name": "Through the Wall", "desc": "Complete a single run of 30 km.", "xp": 600, "tier": "gold", "glyph": "wall"},
    {"code": "legend", "name": "Legend of the Long Run", "desc": "Run the full 42.195 km.", "xp": 2000, "tier": "legendary", "glyph": "crown"},
    {"code": "sector_cleared", "name": "Sector Cleared", "desc": "Finish at least 80% of a week's missions.", "xp": 100, "tier": "bronze", "glyph": "shield"},
    {"code": "flawless_sector", "name": "Flawless Sector", "desc": "Complete every mission in a week.", "xp": 150, "tier": "silver", "glyph": "star"},
    {"code": "hyperlane_4", "name": "Unbroken Hyperlane", "desc": "Clear 4 weeks in a row.", "xp": 300, "tier": "silver", "glyph": "chain"},
    {"code": "hyperlane_12", "name": "Iron Discipline", "desc": "Clear 12 weeks in a row.", "xp": 800, "tier": "gold", "glyph": "chain"},
    {"code": "boss_5", "name": "Boss Hunter", "desc": "Defeat 5 long-run bosses.", "xp": 250, "tier": "silver", "glyph": "skull"},
    {"code": "boss_15", "name": "Boss Slayer", "desc": "Defeat 15 long-run bosses.", "xp": 600, "tier": "gold", "glyph": "skull"},
    {"code": "parsecs_100", "name": "100 Parsecs", "desc": "Run 100 km in total.", "xp": 200, "tier": "bronze", "glyph": "galaxy"},
    {"code": "parsecs_250", "name": "250 Parsecs", "desc": "Run 250 km in total.", "xp": 300, "tier": "silver", "glyph": "galaxy"},
    {"code": "parsecs_500", "name": "500 Parsecs", "desc": "Run 500 km in total.", "xp": 500, "tier": "gold", "glyph": "galaxy"},
    {"code": "parsecs_1000", "name": "Thousand Parsecs", "desc": "Run 1,000 km in total.", "xp": 1000, "tier": "legendary", "glyph": "galaxy"},
    {"code": "droid_maintenance", "name": "Droid Maintenance", "desc": "Complete 10 strength missions.", "xp": 200, "tier": "silver", "glyph": "wrench"},
    {"code": "negative_split", "name": "Negative Split", "desc": "Run the second half of a 5 km+ GPS run faster than the first.", "xp": 200, "tier": "silver", "glyph": "bolt"},
    {"code": "consistency_25", "name": "The Way of Consistency", "desc": "Log 25 runs.", "xp": 300, "tier": "silver", "glyph": "orbit"},
    {"code": "consistency_100", "name": "Centurion", "desc": "Log 100 runs.", "xp": 1000, "tier": "gold", "glyph": "orbit"},
    {"code": "medbay_7", "name": "Med-Bay Regular", "desc": "Complete 7 recovery check-ins.", "xp": 150, "tier": "bronze", "glyph": "heart"},
    {"code": "medbay_30", "name": "Iron Hull", "desc": "Complete 30 recovery check-ins.", "xp": 400, "tier": "silver", "glyph": "heart"},
    {"code": "ledger_4", "name": "Quartermaster's Ledger", "desc": "Weigh in at least once a week for 4 weeks in a row.", "xp": 150, "tier": "bronze", "glyph": "ledger"},
    {"code": "steady_descent", "name": "Steady Descent", "desc": "Lose weight at a safe pace (never more than 1% a week) for 4 weeks in a row.", "xp": 300, "tier": "silver", "glyph": "feather"},
    {"code": "fuelled_boss_3", "name": "Fuelled the Boss", "desc": "Fuel up properly for 3 completed boss fights.", "xp": 200, "tier": "silver", "glyph": "fuel"},
    {"code": "reinforced_hull", "name": "Reinforced Hull", "desc": "Complete 12 guided strength sessions.", "xp": 250, "tier": "silver", "glyph": "wrench"},
    {"code": "nimbara_calm", "name": "Nimbara Calm", "desc": "Complete 10 mobility sessions.", "xp": 200, "tier": "bronze", "glyph": "lotus"},
    # The Forge: bodyweight program, fitness trials and daily steps
    {"code": "forge_first", "name": "Into the Forge", "desc": "Complete your first Forge session.", "xp": 100, "tier": "bronze", "glyph": "anvil"},
    {"code": "forge_25", "name": "Forge-Tempered", "desc": "Complete 25 Forge sessions.", "xp": 300, "tier": "silver", "glyph": "anvil"},
    {"code": "forge_75", "name": "Durasteel", "desc": "Complete 75 Forge sessions.", "xp": 800, "tier": "gold", "glyph": "anvil"},
    {"code": "trial_first", "name": "Baseline Logged", "desc": "Complete your first fitness trial.", "xp": 100, "tier": "bronze", "glyph": "gauge"},
    {"code": "trial_level_up", "name": "Stronger Than Last Month", "desc": "Move up a level in any movement at a fitness trial.", "xp": 200, "tier": "silver", "glyph": "gauge"},
    {"code": "floor_pilot", "name": "Floor Pilot", "desc": "Reach full push-ups (push level 4) at a fitness trial.", "xp": 250, "tier": "silver", "glyph": "bolt"},
    {"code": "steps_streak_7", "name": "Long Patrol", "desc": "Hit your daily step goal 7 days in a row.", "xp": 150, "tier": "bronze", "glyph": "steps"},
    {"code": "steps_week_100k", "name": "100K Week", "desc": "Walk 100,000 steps in one week (Monday to Sunday).", "xp": 250, "tier": "silver", "glyph": "steps"},
    {"code": "steps_million", "name": "Million-Step March", "desc": "Log 1,000,000 steps in total.", "xp": 500, "tier": "gold", "glyph": "steps"},
]
ACHIEVEMENT_BY_CODE = {a["code"]: a for a in ACHIEVEMENTS}
for _planet in PLANETS[:-1]:
    ACHIEVEMENTS.append(
        {
            "code": f"liberated_{_planet['code']}",
            "name": f"{_planet['name']} Liberated",
            "desc": f"Complete 75% of the missions on {_planet['name']}.",
            "xp": 400,
            "tier": "gold",
            "glyph": "planet",
            "planet": _planet["code"],
        }
    )
    ACHIEVEMENT_BY_CODE[ACHIEVEMENTS[-1]["code"]] = ACHIEVEMENTS[-1]


def _pick(options: list[str], seed: str) -> str:
    h = int(hashlib.sha256(seed.encode()).hexdigest(), 16)
    return options[h % len(options)]


BRIEFINGS: dict[str, list[str]] = {
    "runwalk": [
        "Scouts move in bursts across the dunes. Run the intervals, walk to recover, and finish feeling like you could do more.",
        "The sandstorm hides you as long as you keep rhythm. Run, walk, repeat — consistency beats heroics.",
        "Your droid has plotted a safe route through the canyon. Respect the walk breaks; they are part of the mission.",
    ],
    "easy": [
        "Routine perimeter patrol. Keep it conversational — if you can't chat with your droid, slow down.",
        "Recon flight at cruising speed. Easy kilometres build the engine that carries you to the capital.",
        "Quiet sector, clear skies. Relax your shoulders, breathe through your nose, enjoy the patrol.",
    ],
    "strides": [
        "Patrol at cruising speed, then fire the thrusters: short, fast, relaxed bursts to wake up your legs.",
        "Easy recon with a few thruster tests at the end. Smooth and quick, never strained.",
    ],
    "long": [
        "A boss guards this sector. Start slower than feels right, fuel every 40 minutes on longer runs, and finish strong.",
        "The longest mission of the week. Patience is your weapon — the boss falls in the final kilometres.",
        "Pack water, check your gear, steady pace. Bosses aren't defeated by speed; they're outlasted.",
    ],
    "tempo": [
        "Hyperlane run: comfortably hard. You can speak in short phrases, not full sentences.",
        "Hold the hyperlane at threshold — steady, controlled pressure. This is where race fitness is forged.",
    ],
    "intervals": [
        "Starfighter drills. Hard efforts, honest recoveries. Quality over quantity — stop a rep early if form breaks.",
        "Squadron training: fast reps with jog recoveries. Fly hard, recover fully, repeat.",
    ],
    "fartlek": [
        "Evasive manoeuvres! Surge, then cruise. Play with speed — no stopwatch tyranny today.",
        "Asteroid field ahead: weave between fast and easy segments. Keep it playful.",
    ],
    "hills": [
        "Ridge assault: drive up the hill with quick steps and strong arms, jog back down to recover.",
        "Hills are strength training in disguise. Short, powerful climbs, easy descents.",
    ],
    "shakeout": [
        "Pre-flight systems check. A short, easy jog to keep the engines warm. Save everything for the jump.",
    ],
    "race": [
        "This is it. Start slower than you want to, fuel early, and when it gets hard remember every mission that got you here.",
    ],
    "strength": [
        "Droid maintenance day. Strong hips and calves keep the hull together over 42 km.",
        "Recalibrate the chassis: a short strength routine that makes injuries far less likely.",
    ],
    "forge": [
        "Forge day. Brakka has the furnace lit: steady reps, clean form, and stop a set early rather than let it get ugly.",
        "Every rep is a hammer blow on the hull. Work at a pace you could hold for one more round.",
        "Muscle is the engine that burns fuel even while you rest. Show up, do the rounds, go home stronger.",
    ],
    "forge_run": [
        "A patrol around the foundry perimeter. Easy legs, easy breathing: this run feeds the Forge, it doesn't compete with it.",
        "Brakka wants your heart strong as well as your frame. Keep it conversational and come back hungry for the next session.",
        "Out through the cargo tunnels and back. Walk breaks are part of the orders, not a failure of them.",
    ],
    "trial": [
        "Trial day. No heroics: honest reps with clean form. The Forge only needs to know where you stand.",
        "The monthly trial. Whatever the numbers say, they set next month's work at exactly the right level.",
    ],
}

STRENGTH_ROUTINE = (
    "2–3 rounds: 12 squats · 10 reverse lunges per leg · 15 calf raises · 12 glute bridges · "
    "30 s plank · 20 s side plank per side · 10 bird-dogs per side. About 20 minutes."
)


def briefing_for(kind: str, seed: str) -> str:
    return _pick(BRIEFINGS.get(kind, BRIEFINGS["easy"]), seed)


def rank_for_xp(xp: int) -> tuple[int, str, int | None, str | None, int]:
    """Return (index, name, next_threshold, next_name, current_threshold)."""
    idx = 0
    for i, (threshold, _name) in enumerate(RANKS):
        if xp >= threshold:
            idx = i
    current_threshold, name = RANKS[idx]
    if idx + 1 < len(RANKS):
        nxt, nxt_name = RANKS[idx + 1]
        return idx, name, nxt, nxt_name, current_threshold
    return idx, name, None, None, current_threshold
