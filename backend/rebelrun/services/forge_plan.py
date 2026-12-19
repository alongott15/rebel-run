"""Switching between the marathon plan and the Forge, and rebuilding the Forge's future missions.

The Forge reuses the active plan: past missions stay as they are (so XP, streaks and planet
progress are kept) and only the future is replaced. Going back to the marathon starts a fresh
marathon plan from today to the same race date.
"""

from __future__ import annotations

from collections import Counter, defaultdict
from datetime import date, timedelta
from typing import Any

from ..extensions import db
from ..models import FitnessTrial, Plan, PlannedWorkout, User
from . import forge, lore
from .plan_generator import MIN_WEEKS, PlanError, PlanParams, generate_plan, monday_of

HORIZON_MIN_WEEKS = 12
HORIZON_MAX_WEEKS = 52


class FocusError(ValueError):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code


def plan_week1(plan: Plan) -> date:
    """Mirrors the generator: late-week starts begin week 1 on the following Monday."""
    return monday_of(plan.start_date) + timedelta(days=7 if plan.start_date.weekday() >= 3 else 0)


def is_forge(w: PlannedWorkout) -> bool:
    return w.kind == "trial" or (w.kind == "strength" and (w.structure or {}).get("type") == "forge")


def ensure_phase_targets(plan: Plan) -> None:
    summary = dict(plan.summary or {})
    if "phase_targets" in summary:
        return
    counts: dict[str, int] = defaultdict(int)
    for w in plan.workouts:
        if w.kind in lore.RUN_KINDS and w.phase in lore.PLANET_BY_PHASE:
            counts[w.phase] += 1
    summary["phase_targets"] = dict(counts)
    plan.summary = summary


def clear_future(plan: Plan, today: date) -> set[date]:
    """Drop every mission from today on that has no run and isn't done. Returns dates still taken."""
    kept: set[date] = set()
    for w in list(plan.workouts):
        if w.date < today:
            continue
        if w.run is None and w.status != "done":
            plan.workouts.remove(w)
            db.session.delete(w)
        else:
            kept.add(w.date)
    return kept


def horizon_end(plan: Plan, today: date) -> date:
    end = plan.race_date - timedelta(days=1)
    end = max(end, today + timedelta(weeks=HORIZON_MIN_WEEKS))
    return min(end, today + timedelta(weeks=HORIZON_MAX_WEEKS))


def rebuild_summary(plan: Plan, focus: str) -> None:
    """Weekly overview and phase strip, recomputed from the plan's missions."""
    summary = dict(plan.summary or {})
    old_weekly = {w["week"]: w for w in summary.get("weekly", [])}
    week1 = plan_week1(plan)
    by_week: dict[int, list[PlannedWorkout]] = defaultdict(list)
    for w in plan.workouts:
        if w.week_index >= 1:
            by_week[w.week_index].append(w)
    weekly: list[dict[str, Any]] = []
    for wk in sorted(by_week):
        items = by_week[wk]
        if any(w.phase == "forge" for w in items):
            phase = "forge"
        else:
            phases = [w.phase for w in items if w.kind in lore.RUN_KINDS] or [w.phase for w in items]
            phase = Counter(phases).most_common(1)[0][0]
        planet = lore.PLANET_BY_PHASE.get(phase, forge.FORGE_STATION)["code"]
        runs = [w for w in items if w.kind in lore.RUN_KINDS]
        longs = [w.target_distance_km or 0 for w in runs if w.kind in ("long", "race")]
        weekly.append({
            "week": wk,
            "phase": phase,
            "cutback": bool(old_weekly.get(wk, {}).get("cutback")) and phase != "forge",
            "start": (week1 + timedelta(weeks=wk - 1)).isoformat(),
            "planet": planet,
            "km": round(sum(w.target_distance_km or 0 for w in runs), 1),
            "long_run_km": max(longs) if longs else 0,
            "sessions": sum(1 for w in items if w.kind == "strength"),
        })
    phases: list[dict[str, Any]] = []
    for wk in weekly:
        if phases and phases[-1]["phase"] == wk["phase"]:
            phases[-1]["end_week"] = wk["week"]
        else:
            phases.append({"phase": wk["phase"], "planet": wk["planet"], "start_week": wk["week"], "end_week": wk["week"]})
    training = [w for w in weekly if w["phase"] != "race"]
    summary.update({
        "weekly": weekly,
        "phases": phases,
        "total_km": round(sum(w["km"] for w in weekly), 1),
        "peak_long_run_km": max((w["long_run_km"] for w in training), default=0),
        "peak_week_km": max((w["km"] for w in training), default=0),
        "focus": focus,
    })
    plan.summary = summary
    if weekly:
        plan.weeks = max(plan.weeks, weekly[-1]["week"])


def _baseline_due(user: User, today: date) -> bool:
    recent = db.session.scalar(
        db.select(FitnessTrial.id).filter(FitnessTrial.user_id == user.id,
                                          FitnessTrial.date >= today - timedelta(days=56))
    )
    return recent is None


def build_forge_future(user: User, plan: Plan, today: date, *, new_program: bool) -> int:
    """Replace the plan's future with Forge missions. Returns how many missions were added."""
    p = user.profile
    ensure_phase_targets(plan)
    kept = clear_future(plan, today)
    if new_program or p.forge_start is None:
        p.forge_start = forge.program_anchor(today)
    items = forge.generate(
        start=today, end=horizon_end(plan, today), anchor=p.forge_start, days=p.forge_days, runs=p.forge_runs,
        minutes=p.forge_minutes, ability=p.ability, baseline_due=_baseline_due(user, today),
        long_run_day=p.long_run_day,
    )
    week1 = plan_week1(plan)
    added = 0
    for item in items:
        if item["date"] in kept:
            continue
        item["week_index"] = max(0, (monday_of(item["date"]) - week1).days // 7 + 1)
        plan.workouts.append(PlannedWorkout(user_id=user.id, **item))
        added += 1
    db.session.flush()
    rebuild_summary(plan, "bodyweight")
    return added


def switch_to_marathon(user: User, plan: Plan, today: date) -> Plan:
    """Start a fresh marathon plan from today to the same race; the Forge history stays on the old plan."""
    p = user.profile
    race = plan.race_date
    if (monday_of(race) - monday_of(today)).days // 7 + 1 < MIN_WEEKS + (1 if today.weekday() >= 3 else 0):
        raise FocusError(
            "race_too_close",
            f"A marathon plan needs at least {MIN_WEEKS} weeks. Pick a later race date to switch back.",
        )
    params = dict(plan.params or {})
    try:
        result = generate_plan(PlanParams(
            start_date=today,
            race_date=race,
            ability=params.get("ability", p.ability),
            days_per_week=int(params.get("days_per_week", p.days_per_week)),
            long_run_day=int(params.get("long_run_day", p.long_run_day)),
            recent_5k_sec=params.get("recent_5k_sec", p.recent_5k_sec),
            goal_time_sec=params.get("goal_time_sec", p.goal_time_sec),
            strength=bool(params.get("strength", True)),
        ))
    except PlanError as exc:
        raise FocusError("plan_error", str(exc)) from exc
    ensure_phase_targets(plan)
    plan.active = False
    clear_future(plan, today)
    rebuild_summary(plan, "bodyweight")
    s = result["summary"]
    new = Plan(user_id=user.id, start_date=date.fromisoformat(s["start_date"]), race_date=race,
               weeks=s["weeks"], params={**params, "race_date": race.isoformat()}, summary=s)
    db.session.add(new)
    db.session.flush()
    for w in result["workouts"]:
        db.session.add(PlannedWorkout(plan_id=new.id, user_id=user.id, **w))
    return new
