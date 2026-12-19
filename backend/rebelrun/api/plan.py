"""Training plan and mission endpoints."""

from __future__ import annotations

from datetime import date

from flask import Blueprint, jsonify
from sqlalchemy.orm import selectinload

from ..extensions import db
from ..models import Plan, PlannedWorkout, User
from ..schemas import PlanIn, WorkoutPatchIn
from ..security.sessions import current_user, login_required
from ..services.gamification import user_today
from ..services.lore import RUN_KINDS
from ..services.plan_generator import PlanError, PlanParams, generate_plan
from .common import ApiError, parse, plan_dict, workout_dict

bp = Blueprint("plan", __name__, url_prefix="/api")


def active_plan(user: User) -> Plan | None:
    return db.session.scalar(
        db.select(Plan)
        .filter_by(user_id=user.id, active=True)
        .options(selectinload(Plan.workouts).selectinload(PlannedWorkout.run))
        .order_by(Plan.created_at.desc())
    )


def _params(body: PlanIn, today: date) -> PlanParams:
    return PlanParams(
        start_date=today,
        race_date=body.race_date,
        ability=body.ability,
        days_per_week=body.days_per_week,
        long_run_day=body.long_run_day,
        recent_5k_sec=body.recent_5k_sec,
        goal_time_sec=body.goal_time_sec,
        strength=body.strength,
    )


def _generate(body: PlanIn, today: date) -> dict:
    try:
        return generate_plan(_params(body, today))
    except PlanError as exc:
        raise ApiError(400, "plan_error", str(exc)) from exc


@bp.post("/plan/preview")
@login_required
def preview():
    user = current_user()
    today = user_today(user)
    result = _generate(parse(PlanIn), today)
    first = [
        {k: (v.isoformat() if isinstance(v, date) else v) for k, v in w.items()}
        for w in result["workouts"][:10]
    ]
    return jsonify({"summary": result["summary"], "first_workouts": first})


@bp.post("/plan")
@login_required
def create_plan():
    user = current_user()
    today = user_today(user)
    body = parse(PlanIn)
    result = _generate(body, today)

    # Retire old plans: keep history (anything done or linked), drop the future.
    for old in db.session.scalars(db.select(Plan).filter_by(user_id=user.id, active=True)):
        old.active = False
        for w in list(old.workouts):
            if w.date >= today and w.run is None and w.status != "done":
                db.session.delete(w)

    s = result["summary"]
    plan = Plan(
        user_id=user.id,
        start_date=date.fromisoformat(s["start_date"]),
        race_date=body.race_date,
        weeks=s["weeks"],
        params=body.model_dump(mode="json"),
        summary=s,
    )
    db.session.add(plan)
    db.session.flush()
    for w in result["workouts"]:
        db.session.add(PlannedWorkout(plan_id=plan.id, user_id=user.id, **w))

    p = user.profile
    p.ability = body.ability
    p.days_per_week = body.days_per_week
    p.long_run_day = body.long_run_day
    p.race_date = body.race_date
    p.race_name = body.race_name
    p.goal_time_sec = body.goal_time_sec
    p.recent_5k_sec = body.recent_5k_sec
    p.onboarded = True
    p.training_focus = "marathon"
    db.session.commit()
    plan = active_plan(user)
    return jsonify(plan_dict(plan, today)), 201


@bp.get("/plan")
@login_required
def get_plan():
    user = current_user()
    plan = active_plan(user)
    if plan is None:
        raise ApiError(404, "no_plan", "No active plan yet.")
    return jsonify(plan_dict(plan, user_today(user)))


def _owned_workout(user: User, wid: str) -> PlannedWorkout:
    w = db.session.scalar(db.select(PlannedWorkout).filter_by(id=wid, user_id=user.id))
    if w is None:
        raise ApiError(404, "not_found", "Mission not found.")
    return w


@bp.get("/workouts/<wid>")
@login_required
def get_workout(wid: str):
    user = current_user()
    return jsonify(workout_dict(_owned_workout(user, wid), user_today(user)))


@bp.patch("/workouts/<wid>")
@login_required
def patch_workout(wid: str):
    user = current_user()
    today = user_today(user)
    w = _owned_workout(user, wid)
    body = parse(WorkoutPatchIn)
    if body.date is not None and body.date != w.date:
        if w.run is not None or w.status == "done":
            raise ApiError(400, "locked", "Completed missions can't be moved.")
        if body.date < today:
            raise ApiError(400, "invalid_date", "Missions can only be moved to today or later.")
        if body.date > w.plan.race_date:
            raise ApiError(400, "invalid_date", "Missions can't be moved past race day.")
        if abs((body.date - w.date).days) > 7:
            raise ApiError(400, "invalid_date", "Missions can be moved by up to a week.")
        w.date = body.date
    if body.status is not None:
        if body.status == "done" and w.kind in RUN_KINDS:
            raise ApiError(400, "invalid_status", "Log a run to complete a running mission.")
        if w.run is not None and body.status != "planned":
            raise ApiError(400, "locked", "This mission already has a run logged.")
        w.status = body.status
    db.session.commit()
    return jsonify(workout_dict(w, today))
