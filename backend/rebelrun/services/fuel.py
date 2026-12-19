"""Fuel plan: daily energy, protein and carbohydrate targets tied to the training plan.

"Lose slowly, fuel the hard days":
* A modest deficit only on easy, strength and rest days.
* No deficit on long-run ("boss"), race and quality days, the day before a long run, during the
  peak, taper and race phases, when the med-bay scan is red or reports pain, or when weight is
  falling faster than 1% a week.
* Energy: Mifflin-St Jeor resting energy x 1.3 for daily life, plus the day's exercise.
  Without height and age a rougher weight-only estimate is used.
"""

from __future__ import annotations

from datetime import date
from typing import Any

from ..models import CheckIn, PlannedWorkout, Profile, Run, TrainingSession
from . import body as body_svc
from .lore import NON_RUN_KINDS

KCAL_PER_KG = 7700
MAX_DEFICIT = 500           # kcal / day
MAX_DEFICIT_FRACTION = 0.2  # of the day's total
NO_DEFICIT_PHASES = {"peak", "taper", "race"}
BOSS_KINDS = {"long", "race"}
QUALITY_KINDS = {"tempo", "intervals", "fartlek", "hills"}
EASY_KINDS = {"easy", "runwalk", "strides", "shakeout"}
MET = {"strength": 5.0, "mobility": 2.5, "runwalk": 6.0, "run": 8.0}

CARBS = {  # g per kg body weight
    "boss": (6, 8), "load": (5, 7), "quality": (5, 7), "easy": (4, 5), "strength": (3, 5), "rest": (3, 4),
}
HEADLINES = {
    "boss": "Fuel day: boss fight",
    "load": "Load-up day: boss fight tomorrow",
    "quality": "Fuel day: quality mission",
    "easy": "Patrol day",
    "strength": "Droid maintenance day",
    "rest": "Med-bay day",
}
TIPS = {
    "boss": [
        "Carb-rich breakfast 2–3 hours before you start, and nothing new or untested.",
        "On runs over 75 minutes take 30–60 g of carbohydrate an hour (gels, chews, a banana).",
        "Refuel within an hour afterwards: carbs plus 20–30 g of protein.",
    ],
    "load": [
        "Add an extra portion of rice, pasta, bread or potatoes at dinner.",
        "No deficit today: tomorrow's boss is outlasted on a full tank.",
    ],
    "quality": [
        "A small carb snack 60–90 minutes before the session keeps the hard reps hard.",
        "Protein and carbs within an hour afterwards help you recover for the next mission.",
    ],
    "easy": [
        "Build meals around protein and vegetables, and keep some carbs before the run.",
        "Feeling flat on easy runs is a sign to eat a little more, not less.",
    ],
    "strength": [
        "Protein at every meal helps the hull repair after droid maintenance.",
        "Keep the deficit gentle; strength work needs fuel too.",
    ],
    "rest": [
        "Rest days are the easiest days to eat a little less, so keep protein high.",
        "Drink water through the day; thirst often feels like hunger.",
    ],
}


def _round(x: float, step: int) -> int:
    return int(round(x / step) * step)


def resting_energy(profile: Profile, weight_kg: float, on: date) -> tuple[float, bool]:
    """Mifflin-St Jeor when height and age are known (sex optional), else a weight-only estimate."""
    if profile.height_cm and profile.birth_year:
        age = max(16, on.year - profile.birth_year)
        offset = {"male": 5, "female": -161}.get(profile.sex or "", -78)
        return 10 * weight_kg + 6.25 * profile.height_cm - 5 * age + offset, True
    return 22 * weight_kg, False


def _kcal(met: float, weight_kg: float, seconds: float) -> float:
    return met * weight_kg * seconds / 3600


def day_type(missions: list[PlannedWorkout], tomorrow: list[PlannedWorkout]) -> tuple[str, PlannedWorkout | None]:
    active = [m for m in missions if m.status != "skipped"]
    for kinds, label in ((BOSS_KINDS, "boss"), (QUALITY_KINDS, "quality"), (EASY_KINDS, "easy")):
        m = next((m for m in active if m.kind in kinds), None)
        if m is not None:
            return label, m
    if any(m.kind in BOSS_KINDS and m.status != "skipped" for m in tomorrow):
        strength = next((m for m in active if m.kind in NON_RUN_KINDS), None)
        return "load", strength
    m = next((m for m in active if m.kind in NON_RUN_KINDS), None)
    return ("strength", m) if m else ("rest", None)


def fuel_plan(
    *,
    profile: Profile,
    on: date,
    trend_kg: float,
    weekly_rate: float | None,
    phase: str | None,
    missions: list[PlannedWorkout],
    tomorrow: list[PlannedWorkout],
    runs: list[Run],
    sessions: list[TrainingSession],
    checkin: CheckIn | None,
    checkin_level: str | None,
) -> dict[str, Any]:
    # The day's own run decides the type; tomorrow's boss only matters on rest and strength days.
    kind, mission = day_type(missions, tomorrow)

    rest_kcal, precise = resting_energy(profile, trend_kg, on)
    daily_life = rest_kcal * 1.3

    # Exercise: what was actually done today, otherwise what's planned.
    exercise = 0.0
    if runs:
        exercise += sum(r.distance_m / 1000 for r in runs) * trend_kg * 1.0
    else:
        for m in missions:
            if m.status == "skipped" or m.kind in NON_RUN_KINDS:
                continue
            if m.target_distance_km and m.phase != "foundation":
                exercise += m.target_distance_km * trend_kg * 1.0
            elif m.target_duration_sec:
                exercise += _kcal(MET["runwalk"], trend_kg, m.target_duration_sec)
            elif m.target_distance_km:
                exercise += m.target_distance_km * trend_kg * 1.0
    if sessions:
        exercise += sum(_kcal(MET.get(s.kind, 3.0), trend_kg, s.duration_sec) for s in sessions)
    else:
        for m in missions:
            if m.kind in NON_RUN_KINDS and m.status != "skipped":
                exercise += _kcal(MET["strength"], trend_kg, m.target_duration_sec or 25 * 60)

    total = daily_life + exercise

    # Deficit, unless one of the guardrails says this is a day to fuel.
    deficit = 0.0
    paused: str | None = None
    goal = profile.goal_weight_kg
    if not goal:
        paused = "No weight goal set: eating to fuel your training."
    elif trend_kg <= goal:
        paused = "Goal reached: maintenance from here."
    elif body_svc.fast_loss(weekly_rate, trend_kg):
        paused = "You're losing faster than 1% a week, so the deficit is paused until it settles."
    elif checkin is not None and (checkin.pain or checkin_level == "red"):
        paused = "Med-bay flagged you today. Recovery first, so no deficit."
    elif kind in ("boss", "quality"):
        paused = "Hard mission today: fuel it fully."
    elif kind == "load":
        paused = "Boss fight tomorrow: top up the tank tonight."
    elif phase in NO_DEFICIT_PHASES:
        paused = {
            "peak": "Peak weeks carry your biggest runs: no deficit until the taper ends.",
            "taper": "Taper: rest and fuel. The weight you might lose isn't worth a flat race.",
            "race": "Race week: eat well and carb-load. The galaxy awaits.",
        }[phase]
    else:
        rate = profile.goal_rate_kg_week or body_svc.DEFAULT_RATE
        deficit = min(rate * KCAL_PER_KG / 7, MAX_DEFICIT, MAX_DEFICIT_FRACTION * total)

    target = total - deficit
    protein = (1.8 if deficit > 0 else 1.6) * trend_kg
    lo, hi = CARBS[kind]
    return {
        "date": on.isoformat(),
        "day_type": kind,
        "headline": HEADLINES[kind],
        "mission_title": mission.title if mission else None,
        "phase": phase,
        "maintenance_kcal": _round(total, 10),
        "exercise_kcal": _round(exercise, 10),
        "deficit_kcal": _round(deficit, 10),
        "target_kcal": _round(target, 50),
        "protein_g": _round(protein, 5),
        "carbs_g": [_round(lo * trend_kg, 5), _round(hi * trend_kg, 5)],
        "deficit_paused": paused,
        "precise": precise,
        "tips": TIPS[kind],
    }
