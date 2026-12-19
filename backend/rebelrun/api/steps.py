"""Daily steps: Apple Health import, manual entries and the auto-adjusting goal."""

from __future__ import annotations

from datetime import date, timedelta

from flask import Blueprint, jsonify

from ..extensions import db, limiter
from ..models import StepDay
from ..schemas import StepsImportIn, StepsIn, StepsSettingsIn
from ..security.sessions import current_user, login_required
from ..services import forge
from ..services import steps as steps_svc
from ..services.gamification import compute_state, diff_states, user_today
from .common import ApiError, parse

bp = Blueprint("steps", __name__, url_prefix="/api/steps")

MAX_BACKFILL_DAYS = 60


def _state(user):
    today = user_today(user)
    if steps_svc.refresh_goal(user, today):
        steps_svc.apply_current_goal(user)
        db.session.commit()
    return steps_svc.steps_state(user, today)


def _check_day(day: date, today: date) -> None:
    if day > today:
        raise ApiError(400, "invalid_date", "Steps can't be logged for a future day.")
    if day < today - timedelta(days=MAX_BACKFILL_DAYS):
        raise ApiError(400, "invalid_date", f"Steps can be logged for the last {MAX_BACKFILL_DAYS} days.")


def _save(user, rows: list[tuple[date, int]], source: str):
    today = user_today(user)
    for day, _ in rows:
        _check_day(day, today)
    before = compute_state(user)
    for day, n in rows:
        steps_svc.upsert(user, day, n, source)
    db.session.flush()
    steps_svc.refresh_goal(user, today)
    steps_svc.apply_current_goal(user)
    db.session.flush()
    reward = diff_states(before, compute_state(user))
    db.session.commit()
    return reward


@bp.get("")
@login_required
def get_steps():
    return jsonify(_state(current_user()))


@bp.post("/import")
@login_required
@limiter.limit("60 per hour")
def import_steps():
    """Daily totals from Apple Health. Health data replaces what was there for those days."""
    user = current_user()
    body = parse(StepsImportIn)
    latest: dict[date, int] = {}
    for item in body.days:
        latest[item.date] = item.steps
    reward = _save(user, sorted(latest.items()), "health")
    return jsonify({**_state(user), "reward": reward})


@bp.put("/<day>")
@login_required
@limiter.limit("120 per hour")
def put_day(day: str):
    user = current_user()
    try:
        d = date.fromisoformat(day)
    except ValueError as exc:
        raise ApiError(400, "invalid_date", "Use a date like 2027-01-31.") from exc
    body = parse(StepsIn)
    reward = _save(user, [(d, body.steps)], "manual")
    return jsonify({**_state(user), "reward": reward})


@bp.delete("/<day>")
@login_required
def delete_day(day: str):
    user = current_user()
    try:
        d = date.fromisoformat(day)
    except ValueError as exc:
        raise ApiError(400, "invalid_date", "Use a date like 2027-01-31.") from exc
    row = db.session.scalar(db.select(StepDay).filter_by(user_id=user.id, date=d))
    if row is None:
        raise ApiError(404, "not_found", "No steps logged that day.")
    user.step_days.remove(row)
    db.session.delete(row)
    db.session.commit()
    return jsonify(_state(user))


@bp.patch("/settings")
@login_required
def patch_settings():
    """Auto mode reviews the goal weekly; a hand-set goal stays put until changed."""
    user = current_user()
    p = user.profile
    body = parse(StepsSettingsIn)
    data = body.model_dump(exclude_unset=True)
    today = user_today(user)
    if data.get("goal") is not None:
        p.steps_goal = max(forge.STEPS_MIN_GOAL // 2, min(30_000, int(round(data["goal"] / 100.0) * 100)))
        p.steps_goal_set_on = today
        p.steps_goal_started = p.steps_goal_started or today
        p.steps_goal_auto = False if data.get("auto") is None else bool(data["auto"])
    elif data.get("auto") is not None:
        p.steps_goal_auto = bool(data["auto"])
        if p.steps_goal_auto and p.steps_goal is not None:
            p.steps_goal_set_on = today
    steps_svc.refresh_goal(user, today)
    steps_svc.apply_current_goal(user)
    db.session.commit()
    return jsonify(steps_svc.steps_state(user, today))
