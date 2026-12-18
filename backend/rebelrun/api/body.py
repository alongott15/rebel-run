"""Weight-loss journey: body settings, weigh-ins (manual + Apple Health) and the fuel plan."""

from __future__ import annotations

from datetime import date, timedelta
from typing import Any

from flask import Blueprint, jsonify, request

from ..extensions import db, limiter
from ..models import BodyEntry, CheckIn, Plan, PlannedWorkout, Run, TrainingSession, User
from ..schemas import BodyEntryIn, BodyImportIn, BodySettingsIn
from ..security.sessions import current_user, login_required
from ..services import body as body_svc
from ..services.fuel import fuel_plan
from ..services.gamification import compute_state, diff_states, user_today
from ..services.recovery import level as checkin_level
from .common import ApiError, parse

bp = Blueprint("body", __name__, url_prefix="/api/body")


def settings_dict(user: User) -> dict[str, Any]:
    p = user.profile
    return {
        "enabled": bool(p.body_enabled),
        "display": p.body_display or "numbers",
        "height_cm": p.height_cm,
        "birth_year": p.birth_year,
        "sex": p.sex,
        "goal_weight_kg": p.goal_weight_kg,
        "goal_rate_kg_week": p.goal_rate_kg_week,
    }


def entry_dict(e: BodyEntry) -> dict[str, Any]:
    return {"id": e.id, "date": e.date.isoformat(), "weight_kg": round(e.weight_kg, 2),
            "waist_cm": e.waist_cm, "source": e.source}


def _entries(user: User) -> list[BodyEntry]:
    return list(db.session.scalars(db.select(BodyEntry).filter_by(user_id=user.id).order_by(BodyEntry.date)))


def body_state(user: User, today: date | None = None) -> dict[str, Any]:
    today = today or user_today(user)
    entries = _entries(user)
    return {
        "settings": settings_dict(user),
        **body_svc.summary(user.profile, entries, today),
        "entries": [entry_dict(e) for e in reversed(entries[-90:])],
        "fuel": fuel_for(user, today, entries=entries) if user.profile.body_enabled else None,
    }


def _missions_on(user: User, day: date) -> list[PlannedWorkout]:
    return list(
        db.session.scalars(
            db.select(PlannedWorkout).join(Plan)
            .filter(PlannedWorkout.user_id == user.id, PlannedWorkout.date == day, Plan.active.is_(True))
        )
    )


def _phase_on(user: User, day: date, missions: list[PlannedWorkout]) -> str | None:
    if missions:
        return missions[0].phase
    near = db.session.scalars(
        db.select(PlannedWorkout).join(Plan)
        .filter(PlannedWorkout.user_id == user.id, Plan.active.is_(True),
                PlannedWorkout.date >= day - timedelta(days=3), PlannedWorkout.date <= day + timedelta(days=3))
        .order_by(PlannedWorkout.date)
    ).first()
    return near.phase if near else None


def fuel_for(user: User, day: date, entries: list[BodyEntry] | None = None) -> dict[str, Any] | None:
    """Fuel plan for one day, or None until there's a weigh-in to base it on."""
    entries = entries if entries is not None else _entries(user)
    points = body_svc.trend_points([e for e in entries if e.date <= day])
    if not points:
        return None
    rate = body_svc.weekly_rate(points, day)
    missions = _missions_on(user, day)
    checkin = db.session.scalar(db.select(CheckIn).filter_by(user_id=user.id, date=day))
    return fuel_plan(
        profile=user.profile,
        on=day,
        trend_kg=points[-1].trend,
        weekly_rate=rate,
        phase=_phase_on(user, day, missions),
        missions=missions,
        tomorrow=_missions_on(user, day + timedelta(days=1)),
        runs=list(db.session.scalars(db.select(Run).filter_by(user_id=user.id, local_date=day))),
        sessions=list(db.session.scalars(db.select(TrainingSession).filter_by(user_id=user.id, local_date=day))),
        checkin=checkin,
        checkin_level=checkin_level(checkin) if checkin else None,
    )


def _require_enabled(user: User) -> None:
    if not user.profile.body_enabled:
        raise ApiError(409, "body_disabled", "Turn on the weight journey in Settings first.")


@bp.get("")
@login_required
def get_body():
    return jsonify(body_state(current_user()))


@bp.put("/settings")
@login_required
@limiter.limit("60 per hour")
def put_settings():
    user = current_user()
    body = parse(BodySettingsIn)
    sent = body.model_fields_set
    p = user.profile
    today = user_today(user)

    for field in ("height_cm", "birth_year", "sex"):
        if field in sent:
            setattr(p, field, getattr(body, field))
    if "enabled" in sent and body.enabled is not None:
        p.body_enabled = body.enabled
    if "display" in sent and body.display is not None:
        p.body_display = body.display

    if "goal_weight_kg" in sent or "goal_rate_kg_week" in sent:
        goal = body.goal_weight_kg if "goal_weight_kg" in sent else p.goal_weight_kg
        rate = body.goal_rate_kg_week if "goal_rate_kg_week" in sent else p.goal_rate_kg_week
        if goal is None:
            p.goal_weight_kg = p.goal_rate_kg_week = p.goal_set_on = None
        else:
            rate = rate or body_svc.DEFAULT_RATE
            points = body_svc.trend_points(_entries(user))
            current = points[-1].trend if points else None
            if current is None:
                raise ApiError(400, "no_weigh_in", "Log a weigh-in before setting a goal.")
            problems = body_svc.goal_problems(goal, rate, current, p.height_cm)
            if problems:
                db.session.rollback()
                raise ApiError(400, "unsafe_goal", next(iter(problems.values())), fields=problems)
            if goal != p.goal_weight_kg:
                p.goal_set_on = today
            p.goal_weight_kg = round(goal, 1)
            p.goal_rate_kg_week = round(rate, 2)
    elif "height_cm" in sent and p.goal_weight_kg and p.height_cm:
        floor = body_svc.healthy_min_weight(p.height_cm)
        if floor is not None and p.goal_weight_kg < floor:
            db.session.rollback()
            raise ApiError(400, "unsafe_goal", f"Your goal would be below a healthy weight for that height ({floor:.1f} kg). "
                           "Change the goal first.", fields={"goal_weight_kg": "below healthy weight"})
    db.session.commit()
    return jsonify(body_state(user, today))


def _upsert(user: User, day: date, weight: float, waist: float | None, source: str) -> tuple[BodyEntry, bool]:
    e = db.session.scalar(db.select(BodyEntry).filter_by(user_id=user.id, date=day))
    if e is None:
        e = BodyEntry(date=day, weight_kg=weight, waist_cm=waist, source=source)
        user.body_entries.append(e)
        return e, True
    if source == "health" and e.source == "manual":
        return e, False  # a weigh-in typed by hand wins over an imported one for the same day
    e.weight_kg, e.source = weight, source
    if waist is not None:
        e.waist_cm = waist
    return e, True


@bp.post("/entries")
@login_required
@limiter.limit("120 per hour")
def add_entry():
    user = current_user()
    _require_enabled(user)
    body = parse(BodyEntryIn)
    today = user_today(user)
    day = body.date or today
    if day > today or day < today - timedelta(days=365):
        raise ApiError(400, "invalid_date", "Weigh-ins can be logged for today or the past year.")
    before = compute_state(user)
    entry, _ = _upsert(user, day, round(body.weight_kg, 2), body.waist_cm, "manual")
    db.session.flush()
    after = compute_state(user)
    db.session.commit()
    return jsonify({"entry": entry_dict(entry), "body": body_state(user, today), "reward": diff_states(before, after)}), 201


@bp.post("/entries/import")
@login_required
@limiter.limit("30 per hour")
def import_entries():
    """Weights read from Apple Health on the phone (latest per day)."""
    user = current_user()
    _require_enabled(user)
    body = parse(BodyImportIn)
    today = user_today(user)
    before = compute_state(user)
    added = 0
    for item in sorted(body.entries, key=lambda i: i.date):
        if item.date > today or item.date < today - timedelta(days=365):
            continue
        _, changed = _upsert(user, item.date, round(item.weight_kg, 2), None, "health")
        added += int(changed)
    db.session.flush()
    after = compute_state(user)
    db.session.commit()
    return jsonify({"imported": added, "body": body_state(user, today), "reward": diff_states(before, after)})


@bp.delete("/entries/<eid>")
@login_required
def delete_entry(eid: str):
    user = current_user()
    e = db.session.scalar(db.select(BodyEntry).filter_by(id=eid, user_id=user.id))
    if e is None:
        raise ApiError(404, "not_found", "That weigh-in doesn't exist.")
    db.session.delete(e)
    db.session.commit()
    return jsonify(body_state(user))


@bp.get("/fuel")
@login_required
def get_fuel():
    user = current_user()
    _require_enabled(user)
    today = user_today(user)
    raw = request.args.get("date")
    try:
        day = date.fromisoformat(raw) if raw else today
    except ValueError as exc:
        raise ApiError(400, "invalid_date", "Use a YYYY-MM-DD date.") from exc
    if abs((day - today).days) > 14:
        raise ApiError(400, "invalid_date", "Fuel plans cover two weeks either side of today.")
    return jsonify({"fuel": fuel_for(user, day)})
