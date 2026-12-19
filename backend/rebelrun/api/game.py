"""Game state, dashboard and statistics."""

from __future__ import annotations

from datetime import timedelta

from flask import Blueprint, current_app, jsonify

from ..extensions import db
from ..models import Run, TrainingSession
from ..security.sessions import current_user, login_required
from ..services import forge, lore, routines
from ..services import report as report_svc
from ..services import steps as steps_svc
from ..services.forge import FORGE_STATION
from ..services.gamification import compute_state, monday_of, user_today, workout_status
from ..services.hangar import credits, loadout
from .body import body_state
from .common import workout_dict
from .plan import active_plan
from .recovery import recovery_block

bp = Blueprint("game", __name__, url_prefix="/api")


@bp.get("/game")
@login_required
def game():
    user = current_user()
    return jsonify(compute_state(user, user_today(user)))


@bp.get("/dashboard")
@login_required
def dashboard():
    user = current_user()
    today = user_today(user)
    state = compute_state(user, today)
    plan = active_plan(user)
    week_start = monday_of(today)
    week_end = week_start + timedelta(days=6)

    runs_this_week = [r for r in user.runs if week_start <= r.local_date <= week_end]
    km_done = sum(r.distance_m for r in runs_this_week) / 1000

    plan_meta = None
    week_missions: list = []
    today_missions: list = []
    next_mission = None
    km_planned = 0.0
    if plan is not None:
        week = [w for w in plan.workouts if week_start <= w.date <= week_end]
        week_missions = [workout_dict(w, today) for w in week]
        today_missions = [m for m in week_missions if m["date"] == today.isoformat()]
        km_planned = sum(w.target_distance_km or 0 for w in week if w.kind in lore.RUN_KINDS)
        for w in plan.workouts:
            if w.date >= today and workout_status(w, today) in ("today", "upcoming"):
                next_mission = workout_dict(w, today)
                break
        current = next((w for w in plan.workouts if w.date >= week_start), None)
        phase = current.phase if current else "race"
        planet = lore.PLANET_BY_PHASE.get(phase) or FORGE_STATION
        # Mirrors the generator: late-week starts begin week 1 on the following Monday.
        week1 = monday_of(plan.start_date) + timedelta(days=7 if plan.start_date.weekday() >= 3 else 0)
        week_index = (week_start - week1).days // 7 + 1
        plan_meta = {
            "id": plan.id,
            "weeks": plan.weeks,
            "week_index": max(0, min(plan.weeks, week_index)),
            "race_date": plan.race_date.isoformat(),
            "race_name": user.profile.race_name,
            "days_to_race": (plan.race_date - today).days,
            "phase": phase,
            "planet": {k: planet[k] for k in ("code", "name", "biome", "color", "boss", "boss_code", "ally", "lore")},
            "warnings": plan.summary.get("warnings", []),
            "paces": plan.summary.get("paces"),
        }

    forge_week = [m for m in week_missions if m["kind"] == "trial" or (m.get("structure") or {}).get("type") == "forge"]
    unlocked = [a for a in state["achievements"] if a["unlocked_at"]]
    unlocked.sort(key=lambda a: a["unlocked_at"], reverse=True)
    week_runs = [m for m in week_missions if m["kind"] in lore.RUN_KINDS]
    done_score = sum(1 if m["status"] == "completed" else 0.5 if m["status"] == "partial" else 0 for m in week_runs)
    return jsonify(
        {
            "today": today.isoformat(),
            "plan": plan_meta,
            "today_missions": today_missions,
            "next_mission": next_mission,
            "week": {
                "start": week_start.isoformat(),
                "missions": week_missions,
                "km_done": round(km_done, 2),
                "km_planned": round(km_planned, 1),
                "score": round(done_score / len(week_runs), 3) if week_runs else 0,
                "run_missions": len(week_runs),
                "forge_planned": sum(1 for m in forge_week if m["kind"] == "strength"),
                "forge_done": sum(1 for m in forge_week if m["kind"] == "strength" and m["status"] == "done"),
            },
            "focus": user.profile.training_focus or "marathon",
            "steps": _steps_card(user, today),
            "game": {
                "xp": state["xp"],
                "rank": state["rank"],
                "legend": state["legend"],
                "streak": state["streak"],
                "heat": state["heat"],
                "totals": state["totals"],
                "recent_unlocks": unlocked[:4],
                "recent_xp": state["recent_xp"][:6],
                "achievements_unlocked": len(unlocked),
                "achievements_total": len(state["achievements"]),
                "unlocked_codes": state["unlocked_codes"],
                "credits": credits(user, state["xp"]),
            },
            "loadout": loadout(user.profile, user, state["rank"]["index"], set(state["unlocked_codes"])),
            "recovery": recovery_block(user, state["heat"]["level"]),
            "body": _body_card(user, today),
            "session_suggestion": _session_suggestion(user, today, today_missions),
            "report": report_svc.teaser(user, state, report_svc.now_local(user)),
            # Clients fetch /api/weather on their own so a slow weather service never delays the dashboard.
            "weather": (
                {"name": user.profile.weather_city}
                if user.profile.weather_city and current_app.config["WEATHER_ENABLED"] else None
            ),
        }
    )


def _body_card(user, today):
    if not user.profile.body_enabled:
        return None
    s = body_state(user, today)
    return {k: s[k] for k in ("settings", "latest", "trend_kg", "weekly_rate_kg", "goal", "warnings", "stale", "fuel")} | {
        "points": s["points"][-30:],
    }


def _steps_card(user, today):
    s = steps_svc.steps_state(user, today)
    if s["goal"] is None and s["today"]["steps"] is None and not s["days"]:
        return None
    return {k: s[k] for k in ("goal", "auto", "today", "week", "streak", "average_7")}


def _session_suggestion(user, today, today_missions):
    """A guided session that fits today: the planned strength mission, a cool-down after a run, or a rest-day reset."""
    done_today = db.session.scalars(
        db.select(TrainingSession).filter_by(user_id=user.id, local_date=today)
    ).all()
    open_today = [m for m in today_missions if m["status"] not in ("done", "skipped")]
    forge_m = next((m for m in open_today if (m.get("structure") or {}).get("type") == "forge"), None)
    if forge_m is not None:
        p = user.profile
        st = forge_m["structure"]
        routine = forge.describe(st.get("routine", "forge_full_a"), forge.levels_of(p.forge_levels),
                                 minutes=p.forge_minutes, block_week=int(st.get("block_week", 1)),
                                 jumps=bool(p.forge_jumps))
        return {"routine": routine, "workout_id": forge_m["id"], "reason": "On today's plan"}
    if any(m["kind"] == "trial" for m in open_today):
        return None
    strength = next((m for m in open_today if m["kind"] == "strength"), None)
    strength_count = db.session.scalar(
        db.select(db.func.count(TrainingSession.id))
        .filter(TrainingSession.user_id == user.id, TrainingSession.kind == "strength",
                TrainingSession.routine.not_like("forge_%"))
    ) or 0
    level = routines.recommended_level(strength_count)
    if strength is not None:
        code = "strength_a" if strength_count % 2 == 0 else "strength_b"
        return {"routine": routines.describe(code, level), "workout_id": strength["id"],
                "reason": "On today's plan"}
    if any(s.kind == "mobility" for s in done_today):
        return None
    ran_today = db.session.scalar(db.select(Run.id).filter_by(user_id=user.id, local_date=today)) is not None
    if ran_today:
        return {"routine": routines.describe("cooldown", level), "workout_id": None,
                "reason": "After today's run"}
    if not any(m["kind"] in lore.RUN_KINDS for m in today_missions):
        return {"routine": routines.describe("rest_day_reset", level), "workout_id": None,
                "reason": "Med-bay day"}
    return None


@bp.get("/stats")
@login_required
def stats():
    user = current_user()
    today = user_today(user)
    plan = active_plan(user)
    runs = db.session.scalars(db.select(Run).filter_by(user_id=user.id)).all()
    this_monday = monday_of(today)
    weeks = []
    for i in range(15, -1, -1):
        start = this_monday - timedelta(weeks=i)
        end = start + timedelta(days=6)
        actual = sum(r.distance_m for r in runs if start <= r.local_date <= end) / 1000
        planned = 0.0
        if plan is not None:
            planned = sum(
                w.target_distance_km or 0 for w in plan.workouts
                if start <= w.date <= end and w.kind in lore.RUN_KINDS
            )
        weeks.append({"start": start.isoformat(), "km": round(actual, 2), "planned_km": round(planned, 1),
                      "runs": sum(1 for r in runs if start <= r.local_date <= end)})

    def best(dist_km: float):
        cands = [r for r in runs if r.distance_m / 1000 >= dist_km * 0.99 and r.duration_sec > 0]
        if not cands:
            return None
        r = min(cands, key=lambda r: r.duration_sec / r.distance_m)
        pace = r.duration_sec / (r.distance_m / 1000)
        return {"run_id": r.id, "date": r.local_date.isoformat(), "pace_sec_per_km": round(pace),
                "estimated_sec": round(pace * dist_km)}

    rpe_runs = [r for r in sorted(runs, key=lambda r: r.started_at) if r.rpe][-20:]
    return jsonify(
        {
            "weeks": weeks,
            "bests": {"5k": best(5), "10k": best(10), "half": best(21.0975), "marathon": best(42.195)},
            "rpe": [{"date": r.local_date.isoformat(), "rpe": r.rpe, "km": round(r.distance_m / 1000, 1)} for r in rpe_runs],
        }
    )
