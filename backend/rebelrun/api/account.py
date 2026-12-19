"""Account data rights (export / delete), security log, profile and calendar token."""

from __future__ import annotations

import json

from flask import Blueprint, Response, current_app, jsonify

from ..extensions import db, limiter
from ..models import AuditEvent, iso
from ..schemas import PasswordConfirmIn, ProfileIn, StorySeenIn
from ..security import audit
from ..security.passwords import verify_password
from ..security.sessions import current_user, end_current_session, login_required
from ..security.tokens import hash_token, random_token
from ..services import steps as steps_svc
from ..services.gamification import compute_state, user_today
from ..services.hangar import BASE_BLADES, owns
from .body import entry_dict, settings_dict
from .common import ApiError, parse, plan_dict, profile_dict, run_detail, user_dict
from .forge import levels, settings_payload, trial_dict
from .sessions import session_dict

bp = Blueprint("account", __name__, url_prefix="/api")


@bp.get("/profile")
@login_required
def get_profile():
    return jsonify(profile_dict(current_user().profile))


@bp.patch("/profile")
@login_required
def patch_profile():
    user = current_user()
    body = parse(ProfileIn)
    data = body.model_dump(exclude_unset=True)
    if "display_name" in data and data["display_name"]:
        user.display_name = data.pop("display_name")
    data.pop("display_name", None)
    blade = data.get("blade_color")
    if blade and blade not in BASE_BLADES:
        state = compute_state(user)
        if not owns(user, f"blade_{blade}", state["rank"]["index"], set(state["unlocked_codes"])):
            raise ApiError(403, "not_owned", "Unlock that blade in the hangar first.")
    for key, value in data.items():
        if value is not None:
            setattr(user.profile, key, value)
    db.session.commit()
    return jsonify(user_dict(user))


@bp.get("/account/security-log")
@login_required
def security_log():
    user = current_user()
    events = db.session.scalars(
        db.select(AuditEvent).filter_by(user_id=user.id).order_by(AuditEvent.created_at.desc()).limit(50)
    )
    return jsonify(
        {"events": [{"event": e.event, "at": iso(e.created_at), "ip": e.ip, "user_agent": e.user_agent} for e in events]}
    )


@bp.get("/account/export")
@login_required
@limiter.limit("10 per hour")
def export():
    user = current_user()
    today = user_today(user)
    payload = {
        "format": "rebelrun-export-v1",
        "user": user_dict(user),
        "plans": [plan_dict(p, today) for p in user.plans],
        "runs": [run_detail(r) for r in sorted(user.runs, key=lambda r: r.started_at)],
        "body": {
            "settings": settings_dict(user),
            "entries": [entry_dict(e) for e in sorted(user.body_entries, key=lambda e: e.date)],
        },
        "training_sessions": [session_dict(s) for s in sorted(user.training_sessions, key=lambda s: s.started_at)],
        "forge": {
            "focus": user.profile.training_focus,
            "settings": settings_payload(user),
            "levels": levels(user),
            "trials": [trial_dict(t) for t in sorted(user.trials, key=lambda t: t.started_at)],
        },
        "steps": {
            "goal": user.profile.steps_goal,
            "auto": user.profile.steps_goal_auto,
            "days": [steps_svc.day_dict(r) for r in sorted(user.step_days, key=lambda r: r.date)],
        },
        # Heat-aware run timing: the city you picked (coordinates rounded to about 1 km).
        "weather_location": (
            {"name": user.profile.weather_city, "lat": user.profile.weather_lat, "lon": user.profile.weather_lon}
            if user.profile.weather_city else None
        ),
        # Spotify: which account is linked and your soundtracks — never the tokens.
        "spotify": (
            {"display_name": user.spotify.display_name, "soundtracks": user.spotify.settings}
            if user.spotify else None
        ),
    }
    audit.record("data_exported", user.id)
    db.session.commit()
    return Response(
        json.dumps(payload, indent=2),
        mimetype="application/json",
        headers={"Content-Disposition": 'attachment; filename="rebelrun-export.json"'},
    )


@bp.post("/account/delete")
@login_required
@limiter.limit("5 per hour")
def delete_account():
    user = current_user()
    body = parse(PasswordConfirmIn)
    if not verify_password(user.password_hash, body.password):
        audit.record("account_delete_denied", user.id)
        db.session.commit()
        raise ApiError(403, "invalid_password", "Password is incorrect.")
    end_current_session()
    db.session.delete(user)
    db.session.commit()
    return jsonify({"ok": True})


@bp.post("/account/calendar")
@login_required
@limiter.limit("10 per hour")
def create_calendar_token():
    user = current_user()
    token = random_token(32)
    user.calendar_token_hash = hash_token(token)
    audit.record("calendar_token_created", user.id)
    db.session.commit()
    origin = current_app.config["APP_ORIGIN"].rstrip("/")
    https_url = f"{origin}/cal/{token}.ics"
    webcal = https_url.replace("https://", "webcal://", 1).replace("http://", "webcal://", 1)
    return jsonify({"url": https_url, "webcal_url": webcal})


@bp.delete("/account/calendar")
@login_required
def revoke_calendar_token():
    user = current_user()
    user.calendar_token_hash = None
    audit.record("calendar_token_revoked", user.id)
    db.session.commit()
    return jsonify({"ok": True})


@bp.post("/story/seen")
@login_required
def story_seen():
    """Remember which story transmissions the pilot has acknowledged."""
    user = current_user()
    body = parse(StorySeenIn)
    seen = list(user.profile.story_seen or [])
    if body.code not in seen:
        seen = (seen + [body.code])[-200:]
        user.profile.story_seen = seen
        db.session.commit()
    return jsonify({"story_seen": seen})
