"""Run logging: live GPS runs, manual entries and GPX imports."""

from __future__ import annotations

import hashlib
from datetime import datetime

from flask import Blueprint, jsonify, request
from sqlalchemy.orm import selectinload

from ..extensions import db, limiter
from ..models import Plan, PlannedWorkout, Run, User
from ..schemas import UUID_RE, RunIn, RunPatchIn
from ..security.sessions import current_user, login_required
from ..services import lore
from ..services.gamification import completion_ratio, completion_status, compute_state, diff_states, local_datetime
from ..services.geo import track_stats
from ..services.gpx import GpxError, parse_gpx
from .common import ApiError, parse, run_detail, run_summary

bp = Blueprint("runs", __name__, url_prefix="/api/runs")

KIND_PRIORITY = {"race": 0, "long": 1, "tempo": 2, "intervals": 2, "fartlek": 2, "hills": 2}


def _resolve_workout(user: User, workout_id: str | None, local_date, *, auto: bool = True) -> PlannedWorkout | None:
    if workout_id:
        w = db.session.scalar(db.select(PlannedWorkout).filter_by(id=workout_id, user_id=user.id))
        if w is None:
            raise ApiError(404, "not_found", "Mission not found.")
        if w.kind not in lore.RUN_KINDS:
            raise ApiError(400, "not_a_run", "That mission isn't a running mission.")
        if w.run is not None:
            raise ApiError(409, "mission_taken", "That mission already has a run logged.")
        return w
    if not auto:
        return None
    candidates = db.session.scalars(
        db.select(PlannedWorkout)
        .join(Plan)
        .filter(
            PlannedWorkout.user_id == user.id,
            PlannedWorkout.date == local_date,
            Plan.active.is_(True),
            PlannedWorkout.kind.in_(lore.RUN_KINDS),
            PlannedWorkout.status != "skipped",
        )
    ).all()
    free = [w for w in candidates if w.run is None]
    free.sort(key=lambda w: KIND_PRIORITY.get(w.kind, 5))
    return free[0] if free else None


def create_run(user: User, *, client_id: str | None, started_at: datetime, workout_id: str | None, **fields) -> tuple[Run, dict | None, bool]:
    """Create a run (idempotent on client_id) and return (run, reward_diff, created)."""
    if client_id:
        existing = db.session.scalar(db.select(Run).filter_by(user_id=user.id, client_id=client_id))
        if existing is not None:
            return existing, None, False
    before = compute_state(user)
    local_date = local_datetime(user, started_at).date()
    workout = _resolve_workout(user, workout_id, local_date)
    run = Run(started_at=started_at, local_date=local_date, workout=workout, **fields)
    if client_id:
        run.client_id = client_id
    user.runs.append(run)
    db.session.flush()
    after = compute_state(user)
    db.session.commit()
    return run, diff_states(before, after), True


@bp.get("")
@login_required
def list_runs():
    user = current_user()
    limit = min(max(request.args.get("limit", 30, type=int), 1), 100)
    q = db.select(Run).filter_by(user_id=user.id).options(selectinload(Run.workout))
    before = request.args.get("before")
    if before:
        try:
            q = q.filter(Run.started_at < datetime.fromisoformat(before.replace("Z", "")))
        except ValueError as exc:
            raise ApiError(400, "invalid_cursor", "Invalid 'before' parameter.") from exc
    runs = db.session.scalars(q.order_by(Run.started_at.desc()).limit(limit + 1)).all()
    return jsonify({"runs": [run_summary(r) for r in runs[:limit]], "has_more": len(runs) > limit})


@bp.post("")
@login_required
@limiter.limit("60 per hour")
def add_run():
    user = current_user()
    body = parse(RunIn)
    fields: dict = {
        "distance_m": round(body.distance_km * 1000, 1),
        "duration_sec": body.duration_sec,
        "elapsed_sec": body.elapsed_sec,
        "source": body.source,
        "rpe": body.rpe,
        "fueled": body.fueled,
        "notes": body.notes,
    }
    if body.segments:
        segs = [[(lat, lon, t / 1000.0, None) for lat, lon, t in seg] for seg in body.segments]
        # The client's distance is what the runner saw (and may have corrected);
        # the route provides the map and per-km splits.
        stats = track_stats(segs, pause_gap_sec=600)
        fields["route_polyline"] = stats.polyline
        fields["splits"] = stats.splits
        if stats.distance_m / max(body.duration_sec, 1) * 3.6 > 25:
            raise ApiError(400, "implausible", "That route looks faster than a starship — GPS glitch?")
    if fields["distance_m"] < 50:
        raise ApiError(400, "too_short", "That run is too short to log (under 50 m).")
    run, reward, created = create_run(
        user, client_id=body.client_id, started_at=body.started_at, workout_id=body.workout_id, **fields
    )
    return _save_response(run, reward, created)


@bp.post("/import")
@login_required
@limiter.limit("30 per hour")
def import_gpx():
    user = current_user()
    upload = request.files.get("file")
    if upload is None or not upload.filename:
        raise ApiError(400, "no_file", "Choose a .gpx file to import.")
    if not upload.filename.lower().endswith(".gpx"):
        raise ApiError(400, "bad_type", "Only .gpx files can be imported.")
    data = upload.read()
    workout_id = request.form.get("workout_id") or None
    if workout_id and not UUID_RE.match(workout_id):
        raise ApiError(400, "validation_error", "Invalid mission id.")
    try:
        parsed = parse_gpx(data)
    except GpxError as exc:
        raise ApiError(400, "invalid_gpx", str(exc)) from exc
    st = parsed.stats
    if st.distance_m / max(st.moving_sec, 1) * 3.6 > 25:
        raise ApiError(400, "implausible", "That track is faster than a starship — is it a bike ride?")
    client_id = "gpx-" + hashlib.sha256(data).hexdigest()[:40]
    run, reward, created = create_run(
        user,
        client_id=client_id,
        started_at=parsed.started_at,
        workout_id=workout_id,
        distance_m=st.distance_m,
        duration_sec=max(30, st.moving_sec),
        elapsed_sec=st.elapsed_sec,
        source="gpx",
        route_polyline=st.polyline,
        splits=st.splits,
        elevation_gain_m=st.elevation_gain_m,
        avg_hr=parsed.avg_hr,
        notes=parsed.name,
    )
    return _save_response(run, reward, created)


def _save_response(run: Run, reward: dict | None, created: bool):
    status = completion_status(completion_ratio(run.workout, run)) if run.workout else None
    body = {"run": run_detail(run), "reward": reward, "duplicate": not created, "mission_status": status}
    return jsonify(body), 201 if created else 200


def _owned_run(user: User, rid: str) -> Run:
    run = db.session.scalar(db.select(Run).filter_by(id=rid, user_id=user.id))
    if run is None:
        raise ApiError(404, "not_found", "Run not found.")
    return run


@bp.get("/<rid>")
@login_required
def get_run(rid: str):
    return jsonify(run_detail(_owned_run(current_user(), rid)))


@bp.patch("/<rid>")
@login_required
def patch_run(rid: str):
    user = current_user()
    run = _owned_run(user, rid)
    body = parse(RunPatchIn)
    data = body.model_dump(exclude_unset=True)
    before = compute_state(user)
    if "rpe" in data:
        run.rpe = body.rpe
    if "notes" in data:
        run.notes = (body.notes or "").strip() or None
    if "fueled" in data:
        run.fueled = body.fueled
    if body.unlink_workout:
        run.workout = None
    elif body.workout_id and body.workout_id != run.workout_id:
        run.workout = None
        db.session.flush()
        run.workout = _resolve_workout(user, body.workout_id, run.local_date, auto=False)
    db.session.flush()
    after = compute_state(user)
    db.session.commit()
    return jsonify({"run": run_detail(run), "reward": diff_states(before, after)})


@bp.delete("/<rid>")
@login_required
def delete_run(rid: str):
    user = current_user()
    run = _owned_run(user, rid)
    user.runs.remove(run)
    db.session.delete(run)
    db.session.commit()
    return jsonify({"ok": True})
