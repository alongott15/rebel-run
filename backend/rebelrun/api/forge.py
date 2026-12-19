"""The Forge: bodyweight-first program, movement levels, monthly fitness trials and focus switching."""

from __future__ import annotations

from datetime import timedelta
from typing import Any

from flask import Blueprint, jsonify, request

from ..extensions import db, limiter
from ..models import FitnessTrial, PlannedWorkout, TrainingSession, User, iso
from ..schemas import ForgeLevelIn, ForgeSettingsIn, TrialIn
from ..security.sessions import current_user, login_required
from ..services import forge
from ..services.forge_plan import FocusError, build_forge_future, is_forge, switch_to_marathon
from ..services.gamification import compute_state, diff_states, local_datetime, user_today
from ..services.plan_generator import MIN_WEEKS, monday_of
from .common import ApiError, parse, workout_dict
from .plan import active_plan

bp = Blueprint("forge", __name__, url_prefix="/api/forge")


def levels(user: User) -> dict[str, int]:
    return forge.levels_of(user.profile.forge_levels)


def block_week(user: User, day) -> int:
    p = user.profile
    return forge.block_position(p.forge_start, day)[1] if p.forge_start else 1


def trial_dict(t: FitnessTrial) -> dict[str, Any]:
    return {
        "id": t.id,
        "date": t.date.isoformat(),
        "started_at": iso(t.started_at),
        "pushup_variant": t.pushup_variant,
        "pushups": t.pushups,
        "squats": t.squats,
        "plank_sec": t.plank_sec,
        "recovery_hr": t.recovery_hr,
        "baseline": t.baseline,
        "levels_before": t.levels_before or {},
        "levels_after": t.levels_after or {},
        "workout_id": t.workout_id,
    }


def levels_payload(user: User) -> list[dict[str, Any]]:
    lv = levels(user)
    jumps = bool(user.profile.forge_jumps)
    out = []
    for p in forge.PATTERNS:
        ex = forge.exercise_for(p, lv[p], jumps)
        out.append({
            "pattern": p,
            "name": forge.PATTERN_NAMES[p],
            "level": lv[p],
            "exercise": {k: ex[k] for k in ("code", "name", "cue", "per_side")},
            "ladder": forge.ladder(p, jumps),
        })
    return out


def settings_payload(user: User) -> dict[str, Any]:
    p = user.profile
    return {"days": p.forge_days, "runs": p.forge_runs, "minutes": p.forge_minutes, "jumps": bool(p.forge_jumps)}


def forge_state(user: User) -> dict[str, Any]:
    p = user.profile
    today = user_today(user)
    plan = active_plan(user)
    focus = p.training_focus or "marathon"
    workouts = [w for w in plan.workouts if is_forge(w)] if plan else []
    upcoming = [w for w in workouts if w.date >= today and w.status not in ("done", "skipped")]
    next_session = next((w for w in upcoming if w.kind == "strength"), None)
    next_trial = next((w for w in upcoming if w.kind == "trial"), None)
    week_start = monday_of(today)
    week = [w for w in workouts if week_start <= w.date <= week_start + timedelta(days=6)]
    lv = levels(user)
    jumps = bool(p.forge_jumps)
    bw = block_week(user, today)

    def session_card(w: PlannedWorkout | None) -> dict[str, Any] | None:
        if w is None:
            return None
        code = (w.structure or {}).get("routine", "forge_full_a")
        wk = (w.structure or {}).get("block_week", bw)
        return {**workout_dict(w, today),
                "routine": forge.describe(code, lv, minutes=p.forge_minutes, block_week=wk, jumps=jumps)}

    trials = sorted(user.trials, key=lambda t: t.started_at, reverse=True)
    sessions_done = db.session.scalar(
        db.select(db.func.count(TrainingSession.id)).filter(
            TrainingSession.user_id == user.id, TrainingSession.routine.like("forge_%"))
    ) or 0
    weeks_to_race = (monday_of(plan.race_date) - monday_of(today)).days // 7 + 1 if plan else 0
    block = forge.block_position(p.forge_start, today) if p.forge_start else None
    return {
        "today": today.isoformat(),
        "focus": focus,
        "coach": forge.FORGE_COACH,
        "station": forge.FORGE_STATION,
        "has_plan": plan is not None,
        "settings": settings_payload(user),
        "options": {"days": [2, 3, 4, 5], "runs": [0, 1, 2, 3], "minutes": list(forge.MINUTES), "max_weekly": 6},
        "marathon": {
            "race_date": plan.race_date.isoformat() if plan else None,
            "weeks_to_race": weeks_to_race,
            "can_switch_back": plan is not None and weeks_to_race >= MIN_WEEKS + 1,
            "min_weeks": MIN_WEEKS,
        },
        "block": {
            "number": block[0], "week": block[1], "weeks": 4,
            "start": (p.forge_start + timedelta(weeks=(block[0] - 1) * 4)).isoformat(),
            "work_sec": forge.BLOCK_TIMING[block[1]][0], "rest_sec": forge.BLOCK_TIMING[block[1]][1],
        } if block else None,
        "levels": levels_payload(user),
        "next_session": session_card(next_session),
        "next_trial": workout_dict(next_trial, today) if next_trial else None,
        "week": {
            "start": week_start.isoformat(),
            "missions": [workout_dict(w, today) for w in week],
            "sessions_planned": sum(1 for w in week if w.kind == "strength"),
            "sessions_done": sum(1 for w in week if w.kind == "strength" and w.status == "done"),
        },
        "routines": [forge.describe(code, lv, minutes=p.forge_minutes, block_week=bw, jumps=jumps)
                     for code in forge.ROUTINES],
        "trials": [trial_dict(t) for t in trials[:12]],
        "counts": {"sessions": sessions_done, "trials": len(trials)},
        "trial_protocol": {
            "steps": forge.TRIAL_STEPS,
            "step_test_bpm": forge.STEP_TEST_BPM,
            "pushup_variants": [
                {"code": "wall", "name": "Wall push-ups"}, {"code": "incline", "name": "Incline push-ups"},
                {"code": "knee", "name": "Knee push-ups"}, {"code": "full", "name": "Full push-ups"},
            ],
        },
    }


@bp.get("")
@login_required
def get_forge():
    return jsonify(forge_state(current_user()))


@bp.put("/settings")
@login_required
@limiter.limit("30 per hour")
def put_settings():
    user = current_user()
    p = user.profile
    body = parse(ForgeSettingsIn)
    data = body.model_dump(exclude_unset=True)
    days = data.get("days") or p.forge_days
    runs = data["runs"] if data.get("runs") is not None else p.forge_runs
    if days + runs > 6:
        raise ApiError(400, "too_many_days", "Keep at least one full rest day: Forge sessions plus runs can be 6 a week at most.")
    old_focus = p.training_focus or "marathon"
    focus = data.get("focus") or old_focus
    reshape = any(data.get(k) is not None and data[k] != getattr(p, f"forge_{k}") for k in ("days", "runs", "minutes"))
    for key in ("days", "runs", "minutes", "jumps"):
        if data.get(key) is not None:
            setattr(p, f"forge_{key}", data[key])
    today = user_today(user)
    plan = active_plan(user)
    if focus != old_focus or (focus == "bodyweight" and reshape):
        if plan is None:
            raise ApiError(409, "no_plan", "Set up your plan first.")
        try:
            if focus == "bodyweight":
                build_forge_future(user, plan, today, new_program=old_focus != "bodyweight")
            else:
                switch_to_marathon(user, plan, today)
        except FocusError as exc:
            raise ApiError(400, exc.code, str(exc)) from exc
        p.training_focus = focus
    db.session.commit()
    return jsonify(forge_state(user))


@bp.patch("/levels")
@login_required
@limiter.limit("120 per hour")
def patch_level():
    """Easier/harder swaps during a session stick: the next session starts from the new rung."""
    user = current_user()
    body = parse(ForgeLevelIn)
    lv = levels(user)
    lv[body.pattern] = body.level
    user.profile.forge_levels = dict(lv)
    db.session.commit()
    return jsonify({"levels": levels_payload(user)})


@bp.get("/routines/<code>")
@login_required
def get_routine(code: str):
    if code not in forge.ROUTINES:
        raise ApiError(404, "not_found", "Unknown Forge session.")
    user = current_user()
    p = user.profile
    wk = block_week(user, user_today(user))
    wid = request.args.get("workout_id")
    if wid:
        w = db.session.scalar(db.select(PlannedWorkout).filter_by(id=wid, user_id=user.id))
        if w is not None and (w.structure or {}).get("type") == "forge":
            wk = int((w.structure or {}).get("block_week", wk))
    try:
        wk = int(request.args.get("block_week") or wk)
    except ValueError as exc:
        raise ApiError(400, "invalid_week", "Block week must be 1–4.") from exc
    wk = wk if wk in forge.BLOCK_TIMING else 1
    lv = levels(user)
    jumps = bool(p.forge_jumps)
    return jsonify({
        "routine": forge.describe(code, lv, minutes=p.forge_minutes, block_week=wk, jumps=jumps),
        "steps": forge.timeline(code, lv, minutes=p.forge_minutes, block_week=wk, jumps=jumps),
    })


@bp.get("/trials")
@login_required
def list_trials():
    user = current_user()
    return jsonify({"trials": [trial_dict(t) for t in sorted(user.trials, key=lambda t: t.started_at, reverse=True)]})


@bp.post("/trials")
@login_required
@limiter.limit("20 per hour")
def add_trial():
    user = current_user()
    body = parse(TrialIn)
    if body.client_id:
        existing = db.session.scalar(db.select(FitnessTrial).filter_by(user_id=user.id, client_id=body.client_id))
        if existing is not None:
            return jsonify({"trial": trial_dict(existing), "levels": levels_payload(user), "changes": [],
                            "reward": None, "duplicate": True})
    workout: PlannedWorkout | None = None
    if body.workout_id:
        workout = db.session.scalar(db.select(PlannedWorkout).filter_by(id=body.workout_id, user_id=user.id))
        if workout is None or workout.kind != "trial":
            raise ApiError(400, "invalid_workout", "That trial can't complete this mission.")
    before_state = compute_state(user)
    baseline = not user.trials
    current = levels(user)
    suggested = forge.trial_levels(pushup_variant=body.pushup_variant, pushups=body.pushups,
                                   squats=body.squats, plank_sec=body.plank_sec)
    after = forge.apply_trial(current, suggested, baseline)
    t = FitnessTrial(
        date=local_datetime(user, body.started_at).date(), started_at=body.started_at,
        pushup_variant=body.pushup_variant, pushups=body.pushups, squats=body.squats, plank_sec=body.plank_sec,
        recovery_hr=body.recovery_hr, baseline=baseline, levels_before=current, levels_after=after,
        workout_id=workout.id if workout else None,
    )
    if body.client_id:
        t.client_id = body.client_id
    user.trials.append(t)
    user.profile.forge_levels = dict(after)
    if workout is not None and workout.status != "done":
        workout.status = "done"
    db.session.flush()
    reward = diff_states(before_state, compute_state(user))
    db.session.commit()
    changes = [{"pattern": p, "name": forge.PATTERN_NAMES[p], "before": current[p], "after": after[p],
                "exercise": forge.exercise_for(p, after[p], bool(user.profile.forge_jumps))["name"]}
               for p in forge.PATTERNS]
    return jsonify({"trial": trial_dict(t), "levels": levels_payload(user), "changes": changes,
                    "reward": reward, "duplicate": False}), 201


@bp.delete("/trials/<tid>")
@login_required
def delete_trial(tid: str):
    user = current_user()
    t = db.session.scalar(db.select(FitnessTrial).filter_by(id=tid, user_id=user.id))
    if t is None:
        raise ApiError(404, "not_found", "That trial doesn't exist.")
    latest = max(user.trials, key=lambda x: (x.started_at, x.created_at))
    if latest.id == t.id:
        user.profile.forge_levels = dict(t.levels_before or {}) or None  # undo its level changes
    workout_id = t.workout_id
    user.trials.remove(t)
    db.session.delete(t)
    db.session.flush()
    if workout_id:
        still = db.session.scalar(db.select(FitnessTrial.id).filter_by(user_id=user.id, workout_id=workout_id))
        w = db.session.get(PlannedWorkout, workout_id)
        if still is None and w is not None and w.user_id == user.id and w.status == "done":
            w.status = "planned"
    db.session.commit()
    return jsonify({"ok": True, "levels": levels_payload(user)})
