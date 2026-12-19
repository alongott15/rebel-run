"""The Forge: a bodyweight-first program for weight loss, no equipment needed.

* Eight movement patterns, each a six-step ladder from easy to hard. The pilot's level per
  pattern picks the exercise, so every session fits today's strength.
* Four-week blocks: work time grows for three weeks, the fourth is a lighter week that ends
  with a fitness trial. The trial results set the levels for the next block.
* Low impact by default: jumping variants only appear at the top of a ladder, and a setting
  swaps them for a quiet alternative.
* A handful of easy runs (or run/walks) stay in the week so the marathon engine keeps idling.

The server builds the exact timeline so the web app and the iPhone app play the same session.
"""

from __future__ import annotations

import statistics
from datetime import date, timedelta
from typing import Any

from . import lore
from .plan_generator import FOUNDATION_STEPS, monday_of
from .routines import EXERCISES

PATTERNS = ["squat", "lunge", "hinge", "push", "pull", "core", "side", "calf"]
PATTERN_NAMES = {
    "squat": "Squat", "lunge": "Lunge", "hinge": "Hips", "push": "Push",
    "pull": "Pull", "core": "Core", "side": "Side & hips", "calf": "Calves",
}
MAX_LEVEL = 6
DEFAULT_LEVEL = 2


def _ex(code: str, name: str, cue: str, *, per_side: bool = False, jump: bool = False,
        alt: dict[str, Any] | None = None) -> dict[str, Any]:
    out: dict[str, Any] = {"code": code, "name": name, "cue": cue, "per_side": per_side, "jump": jump}
    if alt is not None:
        out["alt"] = alt
    return out


LADDERS: dict[str, list[dict[str, Any]]] = {
    "squat": [
        _ex("sit_to_stand", "Sit-to-stand", "Sit down onto a chair and stand straight back up, hands off your knees."),
        _ex("bw_squat", "Bodyweight squat", "Sit back as if onto a chair, chest up, knees tracking over your toes."),
        _ex("pause_squat", "Pause squat", "Squat down, hold for two seconds at the bottom, then drive up."),
        _ex("split_squat", "Split squat", "Staggered stance, lower straight down, front knee over the ankle.", per_side=True),
        _ex("bulgarian_split_squat", "Bulgarian split squat",
            "Back foot on a sofa or chair, lower slowly until the front thigh is level.", per_side=True),
        _ex("jump_squat", "Jump squat", "Squat, jump softly, land quietly and sink straight into the next one.", jump=True,
            alt=_ex("tempo_bulgarian", "Tempo Bulgarian split squat",
                    "Back foot on a chair, three seconds down, pause, drive up.", per_side=True)),
    ],
    "lunge": [
        _ex("supported_reverse_lunge", "Supported reverse lunge",
            "Hold a chair or wall, step back and lower gently, push back up. Alternate legs."),
        _ex("reverse_lunge", "Reverse lunge", "Step back, lower the back knee gently, drive up through the front heel. Alternate legs."),
        _ex("lateral_lunge", "Lateral lunge", "Step wide, sit back into one hip with the other leg straight. Alternate sides."),
        _ex("step_up", "Step-up", "Use a stair or sturdy step. Drive through the top foot, control the way down. Alternate legs."),
        _ex("deficit_reverse_lunge", "Deficit reverse lunge",
            "Front foot on a low step, step back into a deeper lunge. Alternate legs."),
        _ex("jumping_lunge", "Jumping lunge", "Lunge, jump and switch legs in the air, land softly.", jump=True,
            alt=_ex("step_up_knee_drive", "Step-up with knee drive",
                    "Step up and drive the free knee to hip height, step down slowly. Alternate legs.")),
    ],
    "hinge": [
        _ex("glute_bridge", "Glute bridge", "Feet flat, squeeze your glutes to lift the hips, pause at the top."),
        _ex("bridge_march", "Bridge march", "Hold a bridge and lift one foot at a time without the hips dropping."),
        _ex("single_leg_bridge", "Single-leg bridge", "One foot down, other leg straight. Lift the hips without twisting.", per_side=True),
        _ex("hip_thrust", "Hip thrust", "Shoulders on the sofa edge, feet flat, drive the hips up to a straight line."),
        _ex("single_leg_hip_thrust", "Single-leg hip thrust",
            "Shoulders on the sofa, one foot down, drive up and pause at the top.", per_side=True),
        _ex("single_leg_rdl", "Single-leg Romanian deadlift",
            "Stand on one leg, hips back, reach toward the floor with a flat back, stand tall.", per_side=True),
    ],
    "push": [
        _ex("wall_pushup", "Wall push-up", "Hands on a wall at shoulder height, body straight, chest to the wall."),
        _ex("incline_pushup", "Incline push-up", "Hands on a table or kitchen counter, body in one straight line."),
        _ex("knee_pushup", "Knee push-up", "On the floor from your knees, hips in line, chest to the floor."),
        _ex("pushup", "Push-up", "Hands under the shoulders, body straight from head to heels, chest to the floor."),
        _ex("tempo_pushup", "Tempo push-up", "Three seconds down, a short pause, push up strong."),
        _ex("decline_pushup", "Decline push-up", "Feet on a chair or sofa, hands on the floor, body straight."),
    ],
    "pull": [
        _ex("prone_yt", "Prone Y-T raise", "Lie face down, lift the arms into a Y, then a T, squeezing the shoulder blades."),
        _ex("prone_pulldown", "Prone pulldown", "Face down, arms overhead, pull the elbows down to your ribs as if pulling a bar."),
        _ex("reverse_snow_angel", "Reverse snow angel", "Face down, chest slightly up, sweep the arms from hips to overhead and back."),
        _ex("doorframe_row", "Doorframe row", "Hold both sides of a sturdy door frame, lean back, pull your chest to the frame."),
        _ex("single_arm_doorframe_row", "Single-arm doorframe row",
            "One hand on a sturdy door frame, lean back and pull, keep the hips square.", per_side=True),
        _ex("table_row", "Table row", "Only under a sturdy table: lie beneath it, grip the edge, pull your chest up."),
    ],
    "core": [
        _ex("dead_bug", "Dead bug", "Lower back pressed down, extend opposite arm and leg, breathe out."),
        _ex("kneeling_plank", "Kneeling plank", "Elbows under shoulders, knees down, body straight from head to knees."),
        _ex("plank", "Plank", "Elbows under shoulders, body in one line. Knees down if your form breaks."),
        _ex("plank_shoulder_tap", "Plank shoulder taps", "High plank, feet wide, tap each shoulder without rocking the hips."),
        _ex("bear_plank", "Bear plank hold", "On hands and toes, knees hovering an inch off the floor, back flat."),
        _ex("hollow_hold", "Hollow hold", "On your back, lower back glued down, arms and legs long and just off the floor."),
    ],
    "side": [
        _ex("side_leg_raise", "Side-lying leg raise", "Lie on your side, lift the top leg slightly behind you, toes forward.", per_side=True),
        _ex("knee_side_plank", "Knee side plank", "Elbow under shoulder, knees bent and down, lift the hips.", per_side=True),
        _ex("side_plank", "Side plank", "Elbow under shoulder, feet stacked, hips high.", per_side=True),
        _ex("side_plank_leg_lift", "Side plank with leg lift", "Hold a side plank and lift the top leg slowly.", per_side=True),
        _ex("copenhagen_short", "Short Copenhagen plank",
            "Side plank with the top knee resting on a chair, lift the bottom leg to meet it.", per_side=True),
        _ex("side_plank_reach", "Side plank reach-through",
            "From a side plank, thread the top arm under your body and reach back up.", per_side=True),
    ],
    "calf": [
        _ex("supported_calf_raise", "Supported calf raise", "Hands on a wall, rise onto your toes and lower slowly."),
        _ex("slow_calf_raise", "Slow calf raise", "Rise for one second, lower for three. Hold a wall for balance."),
        _ex("single_leg_calf_raise", "Single-leg calf raise", "One foot at a time, full range, slow on the way down.", per_side=True),
        _ex("single_leg_calf_pause", "Single-leg calf raise with pause", "Pause for two seconds at the top of every rep.", per_side=True),
        _ex("step_calf_raise", "Single-leg calf raise off a step",
            "Ball of one foot on a stair, heel sinks below the step, rise all the way up.", per_side=True),
        _ex("pogo_hops", "Pogo hops", "Small, quick, springy hops on the balls of your feet. Quiet landings.", jump=True,
            alt=_ex("step_calf_slow", "Slow calf raise off a step",
                    "One foot on a stair edge, two-second pause at the top and the bottom.", per_side=True)),
    ],
}

# Each slot is (pattern, level offset): a second pass of a pattern runs one rung easier.
ROUTINES: dict[str, dict[str, Any]] = {
    "forge_full_a": {
        "name": "Forge: Full body A", "short": "Full body A",
        "summary": "Squat, push, hips, pull, core and calves: the whole hull in one session.",
        "slots": [("squat", 0), ("push", 0), ("hinge", 0), ("pull", 0), ("core", 0), ("calf", 0)],
    },
    "forge_full_b": {
        "name": "Forge: Full body B", "short": "Full body B",
        "summary": "Lunges, push, hips, pull, side and core: single-leg work and stability.",
        "slots": [("lunge", 0), ("push", 0), ("hinge", 0), ("pull", 0), ("side", 0), ("core", 0)],
    },
    "forge_upper": {
        "name": "Forge: Upper body & core", "short": "Upper & core",
        "summary": "Push and pull twice over, with core and side work in between.",
        "slots": [("push", 0), ("pull", 0), ("core", 0), ("side", 0), ("push", -1), ("pull", -1)],
    },
    "forge_lower": {
        "name": "Forge: Lower body", "short": "Lower body",
        "summary": "Squats, lunges, hips, calves and side work for strong running legs.",
        "slots": [("squat", 0), ("lunge", 0), ("hinge", 0), ("calf", 0), ("side", 0), ("squat", -1)],
    },
    "forge_core": {
        "name": "Forge: Core & posture", "short": "Core & posture",
        "summary": "Core, sides, hips and upper back: the muscles that hold your posture together.",
        "slots": [("core", 0), ("side", 0), ("hinge", 0), ("pull", 0), ("core", -1), ("side", -1)],
    },
}

# Sessions per week -> (weekdays, routines). Three days alternate A/B/A and B/A/B by week.
SCHEDULES: dict[int, tuple[list[int], list[str]]] = {
    2: ([1, 4], ["forge_full_a", "forge_full_b"]),
    3: ([0, 2, 4], ["forge_full_a", "forge_full_b", "forge_full_a"]),
    4: ([0, 1, 3, 4], ["forge_upper", "forge_lower", "forge_upper", "forge_lower"]),
    5: ([0, 1, 2, 4, 5], ["forge_full_a", "forge_upper", "forge_lower", "forge_full_b", "forge_core"]),
}
RUN_DAY_PREFERENCE = [5, 2, 6, 3, 1, 0, 4]  # Sat, Wed, Sun, Thu, Tue, Mon, Fri

# Block week -> (work seconds, rest seconds). Week 4 is lighter and ends with a trial.
BLOCK_TIMING = {1: (35, 25), 2: (40, 20), 3: (45, 15), 4: (30, 30)}
ROUND_BREAK = 60
MINUTES = (20, 30, 40)

WARMUP = [
    ("march", "March in place", "Lift the knees, swing the arms, breathe.", 40),
    ("arm_circles", "Arm circles", "Small to big circles, forwards then backwards.", 30),
    ("hip_circles", "Hip circles", "Hands on hips, big slow circles both ways.", 30),
    ("good_morning", "Bodyweight good morning", "Hands on hips, hinge forward with a flat back, stand tall.", 40),
    ("squat_reach", "Squat to reach", "Sit into a shallow squat, then stand and reach overhead.", 40),
]
COOLDOWN = [("childs_pose", 40), ("figure_four", 30), ("quad_stretch", 25), ("breathing", 40)]
WARMUP_SEC = sum(s for *_, s in WARMUP)


# --------------------------------------------------------------------------- levels


def clamp_level(level: int) -> int:
    return max(1, min(MAX_LEVEL, int(level)))


def levels_of(stored: dict[str, Any] | None) -> dict[str, int]:
    stored = stored or {}
    out = {}
    for p in PATTERNS:
        try:
            out[p] = clamp_level(stored.get(p, DEFAULT_LEVEL))
        except (TypeError, ValueError):
            out[p] = DEFAULT_LEVEL
    return out


def exercise_for(pattern: str, level: int, jumps: bool = True) -> dict[str, Any]:
    ex = LADDERS[pattern][clamp_level(level) - 1]
    if ex["jump"] and not jumps:
        ex = ex["alt"]
    return ex


def ladder(pattern: str, jumps: bool = True) -> list[dict[str, Any]]:
    return [{**{k: v for k, v in exercise_for(pattern, lvl, jumps).items() if k != "alt"}, "level": lvl}
            for lvl in range(1, MAX_LEVEL + 1)]


# --------------------------------------------------------------------------- blocks


def block_position(anchor: date, day: date) -> tuple[int, int]:
    """(block number, week within the block) for a day; anchor is the program's first Monday."""
    weeks = max(0, (monday_of(day) - monday_of(anchor)).days // 7)
    return weeks // 4 + 1, weeks % 4 + 1


# --------------------------------------------------------------------------- session timeline


def _variant(pattern: str, level: int, jumps: bool) -> dict[str, Any] | None:
    if not 1 <= level <= MAX_LEVEL:
        return None
    ex = exercise_for(pattern, level, jumps)
    return {"level": level, "exercise": ex["code"], "name": ex["name"], "cue": ex["cue"], "per_side": ex["per_side"]}


def _round_steps(code: str, levels: dict[str, int], work: int, rest: int, jumps: bool,
                 rnd: int, rounds: int) -> list[dict[str, Any]]:
    steps: list[dict[str, Any]] = []
    for pattern, offset in ROUTINES[code]["slots"]:
        level = clamp_level(levels[pattern] + offset)
        ex = exercise_for(pattern, level, jumps)
        sides = ["left", "right"] if ex["per_side"] else [None]
        for side in sides:
            steps.append({
                "type": "work", "exercise": ex["code"], "name": ex["name"], "cue": ex["cue"],
                "seconds": work if side is None else max(20, work * 3 // 4), "side": side,
                "round": rnd, "rounds": rounds, "pattern": pattern, "level": level, "offset": offset,
                "easier": _variant(pattern, level - 1, jumps), "harder": _variant(pattern, level + 1, jumps),
            })
            steps.append({"type": "rest", "exercise": ex["code"], "name": "Rest", "cue": "Shake it out and breathe.",
                          "seconds": rest, "side": None, "round": rnd, "rounds": rounds})
    return steps


def _rounds_for(code: str, levels: dict[str, int], minutes: int, block_week: int, jumps: bool) -> int:
    work, rest = BLOCK_TIMING[block_week]
    one = sum(s["seconds"] for s in _round_steps(code, levels, work, rest, jumps, 1, 1))
    cool = sum(sec * (2 if EXERCISES[c].get("per_side") else 1) for c, sec in COOLDOWN)
    # total(r) = warm-up + r rounds + (r - 1) longer breaks - the final rest + cool-down
    budget = minutes * 60 - WARMUP_SEC - cool + (ROUND_BREAK - rest) + rest
    rounds = round(budget / (one + ROUND_BREAK - rest))
    rounds = max(2, min(6, rounds))
    if block_week == 4:
        rounds = max(2, rounds - 1)
    return rounds


def timeline(code: str, levels: dict[str, int], *, minutes: int = 30, block_week: int = 1,
             jumps: bool = True) -> list[dict[str, Any]]:
    block_week = block_week if block_week in BLOCK_TIMING else 1
    work, rest = BLOCK_TIMING[block_week]
    rounds = _rounds_for(code, levels, minutes, block_week, jumps)
    steps: list[dict[str, Any]] = [
        {"type": "warmup", "exercise": c, "name": name, "cue": cue, "seconds": sec, "side": None, "round": 0, "rounds": rounds}
        for c, name, cue, sec in WARMUP
    ]
    for rnd in range(1, rounds + 1):
        part = _round_steps(code, levels, work, rest, jumps, rnd, rounds)
        part.pop()  # the last rest of a round becomes the round break (or the cool-down)
        steps += part
        if rnd < rounds:
            steps.append({"type": "rest", "exercise": "round_break", "name": "Round break",
                          "cue": f"Round {rnd} done. Sip some water, round {rnd + 1} is next.",
                          "seconds": ROUND_BREAK, "side": None, "round": rnd, "rounds": rounds})
    for c, sec in COOLDOWN:
        ex = EXERCISES[c]
        for side in (["left", "right"] if ex.get("per_side") else [None]):
            steps.append({"type": "cooldown", "exercise": c, "name": ex["name"], "cue": ex["cue"],
                          "seconds": sec, "side": side, "round": rounds, "rounds": rounds})
    return steps


def describe(code: str, levels: dict[str, int], *, minutes: int = 30, block_week: int = 1,
             jumps: bool = True) -> dict[str, Any]:
    r = ROUTINES[code]
    steps = timeline(code, levels, minutes=minutes, block_week=block_week, jumps=jumps)
    work, rest = BLOCK_TIMING.get(block_week, BLOCK_TIMING[1])
    moves = []
    for pattern, offset in r["slots"]:
        level = clamp_level(levels[pattern] + offset)
        ex = exercise_for(pattern, level, jumps)
        moves.append({"pattern": pattern, "level": level, "code": ex["code"], "name": ex["name"], "cue": ex["cue"]})
    return {
        "code": code,
        "kind": "strength",
        "program": "forge",
        "name": r["name"],
        "short": r["short"],
        "summary": r["summary"],
        "leader": FORGE_COACH,
        "level": round(sum(m["level"] for m in moves) / len(moves)),
        "minutes": round(sum(s["seconds"] for s in steps) / 60),
        "rounds": steps[0]["rounds"],
        "work_sec": work,
        "rest_sec": rest,
        "block_week": block_week,
        "exercises": [{"code": m["code"], "name": m["name"], "cue": m["cue"]} for m in moves],
        "moves": moves,
    }


# --------------------------------------------------------------------------- fitness trial

TRIAL_STEPS = [
    {"type": "warmup", "test": None, "name": "Warm-up", "seconds": 180,
     "cue": "March in place, arm circles, hip circles and a few easy squats."},
    {"type": "test", "test": "pushups", "name": "Push-up test", "seconds": None,
     "cue": "Pick the hardest push-up you can do with good form and count clean reps until your form breaks."},
    {"type": "rest", "test": None, "name": "Rest", "seconds": 90, "cue": "Shake out the arms and breathe."},
    {"type": "test", "test": "squats", "name": "Squat test", "seconds": 60,
     "cue": "As many full bodyweight squats as you can in 60 seconds. Thighs to about level, stand tall each rep."},
    {"type": "rest", "test": None, "name": "Rest", "seconds": 90, "cue": "Walk around, breathe."},
    {"type": "test", "test": "plank", "name": "Plank hold", "seconds": None,
     "cue": "Elbows under shoulders, body in one line. Hold for as long as your form stays perfect."},
    {"type": "rest", "test": None, "name": "Rest", "seconds": 60, "cue": "Stand up and get your step ready."},
    {"type": "test", "test": "step", "name": "Step test", "seconds": 180,
     "cue": "Step up and down on a stair to the beat: up, up, down, down. Keep going for three minutes."},
    {"type": "test", "test": "pulse", "name": "Recovery pulse", "seconds": 15,
     "cue": "Sit down straight away. Find your pulse at the wrist or neck and count the beats for 15 seconds."},
]
STEP_TEST_BPM = 96  # metronome beats per minute: 24 steps up per minute
PUSHUP_VARIANTS = ("wall", "incline", "knee", "full")


def _band(value: int, cuts: list[int]) -> int:
    level = 1
    for c in cuts:
        if value >= c:
            level += 1
    return level


def trial_levels(*, pushup_variant: str, pushups: int, squats: int, plank_sec: int) -> dict[str, int]:
    """Movement levels suggested by one fitness trial."""
    sq = _band(squats, [15, 25, 35, 45, 55])
    pl = _band(plank_sec, [20, 45, 75, 120, 180])
    if pushup_variant == "wall":
        push = 1 if pushups < 15 else 2
    elif pushup_variant == "incline":
        push = 2 if pushups < 15 else 3
    elif pushup_variant == "knee":
        push = 2 if pushups < 10 else 3 if pushups < 20 else 4
    else:
        push = _band(pushups, [5, 15, 25]) + 2
    return {
        "squat": sq,
        "lunge": max(1, sq - 1) if sq < 6 else 5,
        "calf": sq,
        "hinge": clamp_level(round((sq + pl) / 2)),
        "push": clamp_level(push),
        "pull": min(5, clamp_level(push)),
        "core": pl,
        "side": max(1, pl - 1),
    }


def apply_trial(current: dict[str, int], suggested: dict[str, int], baseline: bool) -> dict[str, int]:
    """A baseline trial sets the levels; later trials move each one by at most one rung."""
    if baseline:
        return {p: clamp_level(suggested[p]) for p in PATTERNS}
    out = {}
    for p in PATTERNS:
        cur, sug = current[p], suggested[p]
        out[p] = clamp_level(max(cur - 1, min(cur + 1, sug)))
    return out


# --------------------------------------------------------------------------- program generation

FORGE_COACH = "brakka"

FORGE_STATION = {
    "code": "forge",
    "phase": "forge",
    "name": "The Forge",
    "biome": "Hidden rebel foundry",
    "color": "#ff9a52",
    "ally": FORGE_COACH,
    "boss_code": "",
    "boss": "The Monthly Trial",
    "lore": (
        "A foundry carved into an asteroid where the Rebellion rebuilds its pilots. Forgemaster Brakka Vey "
        "trains recruits with nothing but their own bodyweight: steady sessions, honest trials, a little "
        "stronger every month."
    ),
}


def _briefing(kind: str, seed: str) -> str:
    return lore.briefing_for(kind, seed)


def _workout(day: date, kind: str, title: str, instructions: str, *, intensity: str, sec: int,
             structure: dict[str, Any] | None, briefing_kind: str | None = None) -> dict[str, Any]:
    return {
        "date": day,
        "week_index": 0,
        "phase": "forge",
        "kind": kind,
        "title": title,
        "briefing": _briefing(briefing_kind or kind, f"{day.isoformat()}-forge-{kind}"),
        "instructions": instructions,
        "intensity": intensity,
        "target_distance_km": None,
        "target_duration_sec": sec,
        "structure": structure,
    }


def _fmt(sec: int) -> str:
    return f"{sec // 60} min" if sec % 60 == 0 else f"{sec // 60}:{sec % 60:02d} min"


def _session(day: date, code: str, block: int, block_week: int, minutes: int) -> dict[str, Any]:
    r = ROUTINES[code]
    work, rest = BLOCK_TIMING[block_week]
    moves = ", ".join(PATTERN_NAMES[p].lower() for p, off in r["slots"] if off == 0)
    light = " Lighter week: fewer rounds, recover well before the trial." if block_week == 4 else ""
    instr = (f"3-min warm-up · rounds of {len(r['slots'])} moves at {work} s on / {rest} s off · short cool-down. "
             f"Moves: {moves}. Your exact exercises follow your current levels.{light}")
    return _workout(day, "strength", r["name"], instr, intensity="strength", sec=minutes * 60,
                    structure={"type": "forge", "routine": code, "block": block, "block_week": block_week},
                    briefing_kind="forge")


def _trial(day: date, block: int, baseline: bool) -> dict[str, Any]:
    title = "Baseline Trial" if baseline else f"Forge Trial {block}"
    instr = ("About 15 minutes: push-ups to form failure, squats for 60 s, a plank hold and a 3-minute step test "
             "with a pulse check. Your results set your levels for the next block.")
    return _workout(day, "trial", title, instr, intensity="test", sec=900,
                    structure={"type": "trial", "block": block, "baseline": baseline})


def _run(day: date, ability: str, block: int, longer: bool) -> dict[str, Any]:
    start = {"couch": 1, "returning": 4}.get(ability)
    if start is None:
        sec = 40 * 60 if longer else 30 * 60
        return _workout(day, "easy", "Long Patrol" if longer else "Foundry Patrol",
                        f"{sec // 60} min easy running. Conversational effort (RPE 3–4/10); walk breaks are fine.",
                        intensity="easy", sec=sec, structure={"zone": "easy"}, briefing_kind="forge_run")
    run, walk, reps = FOUNDATION_STEPS[min(start + block - 1, len(FOUNDATION_STEPS) - 1)]
    if longer and walk:
        reps += 1
    elif longer:
        run += 600
    main_sec = reps * run + max(0, reps - 1) * walk
    if walk:
        main = f"{reps} × ({_fmt(run)} run / {_fmt(walk)} walk)"
    else:
        main = f"{_fmt(run)} continuous easy running"
    instr = f"5 min brisk walk warm-up · {main} · 5 min walk cool-down. Easy, conversational effort (RPE 3–4/10)."
    structure = {
        "type": "intervals", "zone": "easy", "warmup_sec": 300, "cooldown_sec": 300, "reps": reps,
        "segments": [{"kind": "run", "sec": run}] + ([{"kind": "walk", "sec": walk}] if walk else []),
    }
    return _workout(day, "runwalk", "Long Patrol" if longer else "Foundry Patrol", instr,
                    intensity="easy", sec=600 + main_sec, structure=structure, briefing_kind="forge_run")


def run_days(session_days: list[int], runs: int, long_day: int | None = None) -> list[int]:
    prefs = ([long_day] if long_day is not None else []) + RUN_DAY_PREFERENCE
    free = [d for d in dict.fromkeys(prefs) if d not in session_days]
    return sorted(free[:runs])


def program_anchor(today: date) -> date:
    """First Monday of a new program: starting Thursday or later, week 1 begins next Monday."""
    return monday_of(today) + timedelta(days=7 if today.weekday() >= 3 else 0)


def generate(*, start: date, end: date, anchor: date, days: int, runs: int, minutes: int, ability: str,
             baseline_due: bool, long_run_day: int | None = None) -> list[dict[str, Any]]:
    """Forge missions from ``start`` to ``end`` (inclusive). ``anchor`` is the program's first Monday."""
    if days not in SCHEDULES:
        raise ValueError("Forge sessions per week must be 2–5.")
    session_days, codes = SCHEDULES[days]
    r_days = run_days(session_days, runs, long_run_day)
    if long_run_day in r_days:
        long_day: int | None = long_run_day
    else:
        long_day = max(r_days, key=lambda d: (d in (5, 6), d)) if r_days else None
    out: list[dict[str, Any]] = []
    need_baseline = baseline_due
    monday = monday_of(start)
    while monday <= end:
        block, block_week = block_position(anchor, monday)
        week_no = (monday - monday_of(anchor)).days // 7
        week_codes = list(codes)
        if days == 3 and week_no % 2 == 1:
            week_codes = ["forge_full_b", "forge_full_a", "forge_full_b"]
        session_dates = [monday + timedelta(days=d) for d in session_days]
        upcoming = [d for d in session_dates if start <= d <= end]
        trial_day, baseline = None, False
        if need_baseline and upcoming:
            trial_day, baseline = upcoming[0], True
            need_baseline = False
        elif block_week == 4 and upcoming and upcoming[-1] == session_dates[-1]:
            trial_day = upcoming[-1]
        for day, code in zip(session_dates, week_codes, strict=True):
            if not start <= day <= end:
                continue
            if day == trial_day:
                out.append(_trial(day, block, baseline=baseline))
            else:
                out.append(_session(day, code, block, block_week, minutes))
        for d in r_days:
            day = monday + timedelta(days=d)
            if start <= day <= end:
                out.append(_run(day, ability, block, longer=d == long_day and len(r_days) > 1))
        monday += timedelta(days=7)
    out.sort(key=lambda w: (w["date"], w["kind"] != "trial", w["kind"] == "strength"))
    return out


# --------------------------------------------------------------------------- daily steps

STEPS_MIN_GOAL = 4000
STEPS_MAX_GOAL = 12000
STEPS_DEFAULT_GOAL = 6000


def _round500(x: float) -> int:
    return int(round(x / 500.0) * 500)


def initial_step_goal(recent: list[int]) -> int:
    """Start just above what the pilot already does: median of recent days + 500."""
    recent = [s for s in recent if s > 0]
    if len(recent) < 3:
        return STEPS_DEFAULT_GOAL
    return max(STEPS_MIN_GOAL, min(STEPS_MAX_GOAL, _round500(statistics.median(recent) + 500)))


def review_step_goal(goal: int, week: list[int]) -> tuple[int, str]:
    """Weekly review: hit it 5+ days -> +500; 0-1 days out of 5+ logged -> -500; else hold."""
    hits = sum(1 for s in week if s >= goal)
    if len(week) >= 5 and hits >= 5:
        return min(STEPS_MAX_GOAL, goal + 500), "up"
    if len(week) >= 5 and hits <= 1:
        return max(STEPS_MIN_GOAL, goal - 500), "down"
    return goal, "hold"
