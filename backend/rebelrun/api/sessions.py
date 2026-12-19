"""Guided bodyweight strength and mobility sessions."""

from __future__ import annotations

from typing import Any

from flask import Blueprint, jsonify, request

from ..extensions import db, limiter
from ..models import PlannedWorkout, TrainingSession, User, iso
from ..schemas import SessionIn
from ..security.sessions import current_user, login_required
from ..services import forge, routines
from ..services.gamification import compute_state, diff_states, local_datetime
from .common import ApiError, parse

bp = Blueprint("sessions", __name__, url_prefix="/api/sessions")


def routine_meta(code: str) -> dict[str, Any] | None:
    if code in routines.ROUTINES:
        return routines.ROUTINES[code]
    if code in forge.ROUTINES:
        return {**forge.ROUTINES[code], "kind": "strength"}
    return None


def session_dict(s: TrainingSession) -> dict[str, Any]:
    r = routine_meta(s.routine) or {}
    return {
        "id": s.id,
        "kind": s.kind,
        "routine": s.routine,
        "routine_name": r.get("name", s.routine),
        "level": s.level,
        "started_at": iso(s.started_at),
        "local_date": s.local_date.isoformat(),
        "duration_sec": s.duration_sec,
        "rpe": s.rpe,
        "workout_id": s.workout_id,
        "program": "forge" if s.routine in forge.ROUTINES else "classic",
    }


def strength_level(user: User) -> int:
    done = db.session.scalar(
        db.select(db.func.count(TrainingSession.id))
        .filter(TrainingSession.user_id == user.id, TrainingSession.kind == "strength",
                TrainingSession.routine.not_like("forge_%"))
    ) or 0
    return routines.recommended_level(done)


@bp.get("/routines")
@login_required
def list_routines():
    level = strength_level(current_user())
    return jsonify({"level": level, "routines": routines.catalog(level)})


@bp.get("/routines/<code>")
@login_required
def get_routine(code: str):
    if code not in routines.ROUTINES:
        raise ApiError(404, "not_found", "Unknown session.")
    user = current_user()
    try:
        level = int(request.args.get("level") or strength_level(user))
    except ValueError as exc:
        raise ApiError(400, "invalid_level", "Level must be 1, 2 or 3.") from exc
    level = max(1, min(3, level))
    return jsonify({"routine": routines.describe(code, level), "steps": routines.timeline(code, level)})


@bp.get("")
@login_required
def list_sessions():
    user = current_user()
    rows = db.session.scalars(
        db.select(TrainingSession).filter_by(user_id=user.id).order_by(TrainingSession.started_at.desc()).limit(50)
    ).all()
    counts = dict(
        db.session.execute(
            db.select(TrainingSession.kind, db.func.count(TrainingSession.id))
            .filter(TrainingSession.user_id == user.id).group_by(TrainingSession.kind)
        ).all()
    )
    forge_count = db.session.scalar(
        db.select(db.func.count(TrainingSession.id))
        .filter(TrainingSession.user_id == user.id, TrainingSession.routine.like("forge_%"))
    ) or 0
    return jsonify({"sessions": [session_dict(s) for s in rows],
                    "counts": {"strength": counts.get("strength", 0), "mobility": counts.get("mobility", 0),
                               "forge": forge_count},
                    "level": strength_level(user)})


@bp.post("")
@login_required
@limiter.limit("60 per hour")
def add_session():
    user = current_user()
    body = parse(SessionIn)
    r = routine_meta(body.routine)
    if r is None:
        raise ApiError(400, "unknown_routine", "Unknown session.")
    is_forge = body.routine in forge.ROUTINES
    if not is_forge and body.level > 3:
        raise ApiError(400, "invalid_level", "Level must be 1, 2 or 3.")
    if body.client_id:
        existing = db.session.scalar(db.select(TrainingSession).filter_by(user_id=user.id, client_id=body.client_id))
        if existing is not None:
            return jsonify({"session": session_dict(existing), "reward": None, "duplicate": True})
    workout: PlannedWorkout | None = None
    if body.workout_id:
        workout = db.session.scalar(db.select(PlannedWorkout).filter_by(id=body.workout_id, user_id=user.id))
        if workout is None or workout.kind != "strength" or r["kind"] != "strength":
            raise ApiError(400, "invalid_workout", "That session can't complete this mission.")
        if (workout.structure or {}).get("type") == "forge" and not is_forge:
            raise ApiError(400, "invalid_workout", "Complete a Forge mission with a Forge session.")
    before = compute_state(user)
    s = TrainingSession(
        kind=r["kind"], routine=body.routine, level=body.level if r["kind"] == "strength" else 1,
        started_at=body.started_at, local_date=local_datetime(user, body.started_at).date(),
        duration_sec=body.duration_sec, rpe=body.rpe, workout_id=workout.id if workout else None,
    )
    if body.client_id:
        s.client_id = body.client_id
    user.training_sessions.append(s)
    if workout is not None and workout.status != "done":
        workout.status = "done"
    db.session.flush()
    after = compute_state(user)
    db.session.commit()
    return jsonify({"session": session_dict(s), "reward": diff_states(before, after), "duplicate": False}), 201


@bp.delete("/<sid>")
@login_required
def delete_session(sid: str):
    user = current_user()
    s = db.session.scalar(db.select(TrainingSession).filter_by(id=sid, user_id=user.id))
    if s is None:
        raise ApiError(404, "not_found", "That session doesn't exist.")
    workout_id = s.workout_id
    db.session.delete(s)
    db.session.flush()
    if workout_id:
        still = db.session.scalar(db.select(TrainingSession.id).filter_by(user_id=user.id, workout_id=workout_id))
        w = db.session.get(PlannedWorkout, workout_id)
        if still is None and w is not None and w.user_id == user.id and w.status == "done":
            w.status = "planned"
    db.session.commit()
    return jsonify({"ok": True})
