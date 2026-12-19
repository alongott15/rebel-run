"""Shared API helpers: body parsing, errors and serializers."""

from __future__ import annotations

from typing import Any, TypeVar

from flask import abort, jsonify, make_response, request
from pydantic import BaseModel, ValidationError

from ..models import Plan, PlannedWorkout, Profile, Run, User, iso
from ..services import lore
from ..services.forge import FORGE_STATION
from ..services.gamification import workout_status
from ..services.geo import decode_polyline, encode_polyline, simplify

M = TypeVar("M", bound=BaseModel)


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str, **extra: Any):
        super().__init__(message)
        self.status, self.code, self.message, self.extra = status, code, message, extra


def error_response(status: int, code: str, message: str, **extra: Any):
    resp = make_response(jsonify({"error": code, "message": message, **extra}), status)
    return resp


def parse[M: BaseModel](model: type[M]) -> M:
    if not request.is_json:
        abort(415, description="Send JSON (Content-Type: application/json).")
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        abort(400, description="Request body must be a JSON object.")
    try:
        return model.model_validate(data)
    except ValidationError as exc:
        fields: dict[str, list[str]] = {}
        for err in exc.errors(include_url=False, include_input=False):
            loc = ".".join(str(p) for p in err["loc"]) or "body"
            msg = err["msg"].removeprefix("Value error, ")
            fields.setdefault(loc, []).append(msg)
        first = next(iter(fields.values()))[0] if fields else "Invalid input."
        raise ApiError(400, "validation_error", first, fields=fields) from None


# --------------------------------------------------------------------------- serializers


def profile_dict(p: Profile) -> dict[str, Any]:
    return {
        "units": p.units,
        "blade_color": p.blade_color,
        "ability": p.ability,
        "days_per_week": p.days_per_week,
        "long_run_day": p.long_run_day,
        "race_date": p.race_date.isoformat() if p.race_date else None,
        "race_name": p.race_name,
        "goal_time_sec": p.goal_time_sec,
        "recent_5k_sec": p.recent_5k_sec,
        "timezone": p.timezone,
        "reminder_time": p.reminder_time,
        "onboarded": p.onboarded,
        "intro_seen": p.intro_seen,
        "droid_skin": p.droid_skin or "classic",
        "title": p.title or "title_recruit",
        "ship": p.ship or {"hull": "scout", "engine": "standard", "paint": "rebel"},
        "story_seen": p.story_seen or [],
        "body_enabled": bool(p.body_enabled),
        "body_display": p.body_display or "numbers",
        "training_focus": p.training_focus or "marathon",
        "weather_city": p.weather_city,
    }


def user_dict(u: User) -> dict[str, Any]:
    return {
        "id": u.id,
        "email": u.email,
        "display_name": u.display_name,
        "created_at": iso(u.created_at),
        "has_password": bool(u.password_hash),
        "passkey_count": len(u.passkeys),
        "calendar_enabled": bool(u.calendar_token_hash),
        "profile": profile_dict(u.profile),
    }


def run_summary(r: Run) -> dict[str, Any]:
    return {
        "id": r.id,
        "started_at": iso(r.started_at),
        "local_date": r.local_date.isoformat(),
        "distance_km": round(r.distance_m / 1000, 3),
        "duration_sec": r.duration_sec,
        "source": r.source,
        "rpe": r.rpe,
        "workout_id": r.workout_id,
        "workout_title": r.workout.title if r.workout else None,
        "workout_kind": r.workout.kind if r.workout else None,
        "has_route": bool(r.route_polyline),
        "route_preview": route_preview(r.route_polyline),
    }


def route_preview(polyline: str | None) -> str | None:
    """A heavily simplified route for list thumbnails."""
    if not polyline:
        return None
    coords = decode_polyline(polyline)
    return encode_polyline(simplify(coords, tolerance_m=15, max_points=80))


def run_detail(r: Run) -> dict[str, Any]:
    return {
        **run_summary(r),
        "elapsed_sec": r.elapsed_sec,
        "notes": r.notes,
        "elevation_gain_m": r.elevation_gain_m,
        "avg_hr": r.avg_hr,
        "splits": r.splits or [],
        "route": r.route_polyline,
        "fueled": r.fueled,
        "created_at": iso(r.created_at),
    }


def workout_dict(w: PlannedWorkout, today) -> dict[str, Any]:
    planet = lore.PLANET_BY_PHASE.get(w.phase) or (FORGE_STATION if w.phase == "forge" else lore.PLANETS[0])
    run = w.run
    return {
        "id": w.id,
        "date": w.date.isoformat(),
        "week_index": w.week_index,
        "phase": w.phase,
        "planet": planet["code"],
        "kind": w.kind,
        "title": w.title,
        "briefing": w.briefing,
        "instructions": w.instructions,
        "intensity": w.intensity,
        "target_distance_km": w.target_distance_km,
        "target_duration_sec": w.target_duration_sec,
        "structure": w.structure,
        "status": workout_status(w, today),
        "xp": lore.FORGE_SESSION_XP if (w.structure or {}).get("type") == "forge" else lore.MISSION_XP.get(w.kind, 50),
        "run": (
            {"id": run.id, "distance_km": round(run.distance_m / 1000, 2), "duration_sec": run.duration_sec}
            if run else None
        ),
    }


def plan_dict(plan: Plan, today, include_workouts: bool = True) -> dict[str, Any]:
    out = {
        "id": plan.id,
        "created_at": iso(plan.created_at),
        "start_date": plan.start_date.isoformat(),
        "race_date": plan.race_date.isoformat(),
        "weeks": plan.weeks,
        "params": plan.params,
        "summary": plan.summary,
    }
    if include_workouts:
        out["workouts"] = [workout_dict(w, today) for w in plan.workouts]
    return out
