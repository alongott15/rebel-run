"""Guided bodyweight sessions: no equipment needed (a wall, a step or a sturdy chair at most).

Strength circuits ("droid maintenance") come in three levels that progress with practice;
mobility flows are fixed holds. The server builds the exact step timeline so the web app
and the iPhone app play the same session.
"""

from __future__ import annotations

from typing import Any

EXERCISES: dict[str, dict[str, Any]] = {
    # strength
    "squat": {"name": "Bodyweight squat", "cue": "Sit back as if onto a chair, chest up, knees tracking over toes."},
    "reverse_lunge": {"name": "Reverse lunge", "cue": "Step back, lower the back knee gently, drive up through the front heel. Alternate legs."},
    "glute_bridge": {"name": "Glute bridge", "cue": "Feet flat, squeeze your glutes to lift the hips, pause at the top."},
    "incline_pushup": {"name": "Push-up (incline OK)", "cue": "Hands on a wall, table or the floor. Body straight from head to heels."},
    "side_plank": {"name": "Side plank", "cue": "Elbow under shoulder, hips high. Knees down to make it easier.", "per_side": True},
    "calf_raise": {"name": "Calf raise", "cue": "Rise onto your toes slowly, lower slower. Hold a wall for balance."},
    "dead_bug": {"name": "Dead bug", "cue": "Lower back pressed down, extend opposite arm and leg, breathe out."},
    "step_up": {"name": "Step-up", "cue": "Use a stair or sturdy step. Drive through the top foot, control the way down. Alternate legs."},
    "single_leg_bridge": {"name": "Single-leg bridge", "cue": "One foot down, other leg straight. Lift the hips without twisting.", "per_side": True},
    "wall_sit": {"name": "Wall sit", "cue": "Back against the wall, thighs as close to parallel as is comfortable."},
    "bird_dog": {"name": "Bird dog", "cue": "On hands and knees, reach opposite arm and leg long, keep the hips level. Alternate."},
    "plank": {"name": "Plank", "cue": "Elbows under shoulders, body in one line. Knees down if your form breaks."},
    "single_leg_calf_raise": {"name": "Single-leg calf raise", "cue": "One foot at a time, full range, slow on the way down.", "per_side": True},
    "side_leg_raise": {"name": "Side-lying leg raise", "cue": "Lie on your side, lift the top leg slightly behind you, toes forward.", "per_side": True},
    "clamshell": {"name": "Clamshell", "cue": "Knees bent, feet together, open the top knee without rolling back.", "per_side": True},
    "split_squat": {"name": "Split squat", "cue": "Staggered stance, lower straight down, front knee over the ankle.", "per_side": True},
    # mobility
    "breathing": {"name": "Box breathing", "cue": "In for four, hold for four, out for four, hold for four."},
    "cat_cow": {"name": "Cat–cow", "cue": "On hands and knees, round the back slowly, then let it dip. Move with your breath."},
    "down_dog": {"name": "Downward dog", "cue": "Hips high, pedal the heels gently, long spine."},
    "low_lunge": {"name": "Low lunge", "cue": "Back knee down, hips forward until the front of the hip stretches.", "per_side": True},
    "figure_four": {"name": "Figure-four stretch", "cue": "On your back, ankle over the opposite knee, pull the leg in.", "per_side": True},
    "hamstring_stretch": {"name": "Hamstring stretch", "cue": "Leg up on a strap, towel or wall, knee soft, back flat.", "per_side": True},
    "calf_stretch": {"name": "Calf stretch", "cue": "Hands on a wall, back leg straight, heel down.", "per_side": True},
    "quad_stretch": {"name": "Standing quad stretch", "cue": "Hold a wall, heel to glute, knees together.", "per_side": True},
    "open_book": {"name": "Open book", "cue": "Lying on your side, knees bent, open the top arm across and follow it with your eyes.", "per_side": True},
    "ninety_ninety": {"name": "90/90 hip switch", "cue": "Sit with both knees bent at 90°, rotate the knees side to side slowly."},
    "ankle_circles": {"name": "Ankle circles", "cue": "Slow circles in both directions.", "per_side": True},
    "childs_pose": {"name": "Child's pose", "cue": "Knees wide, arms long, let your breathing slow down."},
}

STRENGTH_LEVELS = {  # work seconds, rest seconds, rounds
    1: (30, 30, 2),
    2: (40, 20, 2),
    3: (45, 15, 3),
}

ROUTINES: dict[str, dict[str, Any]] = {
    "strength_a": {
        "kind": "strength", "name": "Droid maintenance A", "leader": "bx42",
        "summary": "Legs, hips and core for runners: squats, lunges, bridges, push-ups, planks.",
        "exercises": ["squat", "reverse_lunge", "glute_bridge", "incline_pushup", "side_plank", "calf_raise", "dead_bug"],
    },
    "strength_b": {
        "kind": "strength", "name": "Droid maintenance B", "leader": "bx42",
        "summary": "Single-leg strength and stability: step-ups, bridges, wall sit, bird dogs.",
        "exercises": ["step_up", "single_leg_bridge", "wall_sit", "bird_dog", "plank", "single_leg_calf_raise", "side_leg_raise"],
    },
    "core_hips": {
        "kind": "strength", "name": "Core & hips (short)", "leader": "bx42",
        "summary": "Twelve-minute hull check for the muscles that keep your stride steady.",
        "exercises": ["dead_bug", "clamshell", "bird_dog", "glute_bridge", "plank", "split_squat"],
        "rounds_override": 1,
    },
    "nimbara_flow": {
        "kind": "mobility", "name": "Nimbara flow", "leader": "seraphine", "hold": 45,
        "summary": "Fifteen gentle minutes of yoga-style mobility for hips, hamstrings and calves.",
        "exercises": ["breathing", "cat_cow", "down_dog", "low_lunge", "figure_four", "hamstring_stretch", "calf_stretch", "childs_pose"],
    },
    "cooldown": {
        "kind": "mobility", "name": "Post-run cool-down", "leader": "kiri", "hold": 35,
        "summary": "Eight minutes of stretches right after a run.",
        "exercises": ["quad_stretch", "calf_stretch", "hamstring_stretch", "low_lunge", "figure_four", "childs_pose"],
    },
    "rest_day_reset": {
        "kind": "mobility", "name": "Rest-day reset", "leader": "seraphine", "hold": 50,
        "summary": "Twelve minutes to loosen the back, hips and ankles on a med-bay day.",
        "exercises": ["breathing", "cat_cow", "open_book", "ninety_ninety", "ankle_circles", "childs_pose"],
    },
}

TRANSITION = 10  # seconds to get into position between mobility holds / sides


def recommended_level(strength_sessions_done: int) -> int:
    return 1 + min(2, strength_sessions_done // 6)


def timeline(code: str, level: int = 1) -> list[dict[str, Any]]:
    r = ROUTINES[code]
    steps: list[dict[str, Any]] = []
    if r["kind"] == "strength":
        work, rest, rounds = STRENGTH_LEVELS[max(1, min(3, level))]
        rounds = r.get("rounds_override", rounds)
        for rnd in range(1, rounds + 1):
            for ex_code in r["exercises"]:
                ex = EXERCISES[ex_code]
                sides = ["left", "right"] if ex.get("per_side") else [None]
                for side in sides:
                    steps.append({"type": "work", "exercise": ex_code, "name": ex["name"], "cue": ex["cue"],
                                  "seconds": work if side is None else max(20, work * 3 // 4), "side": side,
                                  "round": rnd, "rounds": rounds})
                    steps.append({"type": "rest", "exercise": ex_code, "name": "Rest", "cue": "Shake it out and breathe.",
                                  "seconds": rest, "side": None, "round": rnd, "rounds": rounds})
        if steps and steps[-1]["type"] == "rest":
            steps.pop()
    else:
        hold = r["hold"]
        for ex_code in r["exercises"]:
            ex = EXERCISES[ex_code]
            sides = ["left", "right"] if ex.get("per_side") else [None]
            for side in sides:
                steps.append({"type": "transition", "exercise": ex_code, "name": f"Next: {ex['name']}",
                              "cue": ex["cue"], "seconds": TRANSITION, "side": side, "round": 1, "rounds": 1})
                steps.append({"type": "hold", "exercise": ex_code, "name": ex["name"], "cue": ex["cue"],
                              "seconds": hold * 2 if ex_code == "breathing" else hold, "side": side,
                              "round": 1, "rounds": 1})
    return steps


def describe(code: str, level: int) -> dict[str, Any]:
    r = ROUTINES[code]
    steps = timeline(code, level)
    return {
        "code": code,
        "kind": r["kind"],
        "name": r["name"],
        "summary": r["summary"],
        "leader": r["leader"],
        "level": level if r["kind"] == "strength" else None,
        "minutes": round(sum(s["seconds"] for s in steps) / 60),
        "exercises": [{"code": e, **{k: EXERCISES[e][k] for k in ("name", "cue")}} for e in r["exercises"]],
    }


def catalog(strength_level: int) -> list[dict[str, Any]]:
    return [describe(code, strength_level) for code in ROUTINES]
