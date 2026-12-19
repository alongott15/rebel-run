"""Heat-aware run timing: pick a city, get the coolest window for today's (or tomorrow's) run."""

from __future__ import annotations

from datetime import timedelta

from flask import Blueprint, current_app, jsonify, request

from ..extensions import db, limiter
from ..schemas import WeatherLocationIn
from ..security.sessions import current_user, login_required
from ..services import lore
from ..services import weather as wx
from ..services.gamification import workout_status
from .common import ApiError, parse, workout_dict
from .plan import active_plan

bp = Blueprint("weather", __name__, url_prefix="/api/weather")

ATTRIBUTION = {"name": "Open-Meteo.com", "url": "https://open-meteo.com/"}


def _require_enabled() -> None:
    if not current_app.config["WEATHER_ENABLED"]:
        raise ApiError(404, "weather_disabled", "Weather is turned off on this server.")


def _location(p) -> dict | None:
    if not p.weather_city or p.weather_lat is None or p.weather_lon is None:
        return None
    return {"name": p.weather_city, "lat": p.weather_lat, "lon": p.weather_lon}


def _fetch(fn, *args):
    try:
        return fn(*args)
    except wx.WeatherError as exc:
        raise ApiError(exc.status, exc.code, exc.message) from None


@bp.get("/places")
@login_required
@limiter.limit("30 per minute")
def places():
    _require_enabled()
    q = " ".join((request.args.get("q") or "").split())
    if not 2 <= len(q) <= 60:
        raise ApiError(400, "validation_error", "Type 2 to 60 characters of a city name.")
    return jsonify({"places": _fetch(wx.search_places, q), "attribution": ATTRIBUTION})


@bp.get("/location")
@login_required
def get_location():
    return jsonify({"location": _location(current_user().profile)})


@bp.put("/location")
@login_required
@limiter.limit("30 per hour")
def put_location():
    _require_enabled()
    data = parse(WeatherLocationIn)
    p = current_user().profile
    p.weather_city = data.name
    p.weather_lat = wx.round_coord(data.lat)
    p.weather_lon = wx.round_coord(data.lon)
    db.session.commit()
    return jsonify({"location": _location(p)})


@bp.delete("/location")
@login_required
def delete_location():
    p = current_user().profile
    p.weather_city = p.weather_lat = p.weather_lon = None
    db.session.commit()
    return jsonify({"location": None})


def _candidates(user, today):
    """Today's open run, then tomorrow's run, then plain today/tomorrow."""
    plan = active_plan(user)
    todays = tomorrows = None
    if plan is not None:
        for w in plan.workouts:
            if w.kind not in lore.RUN_KINDS:
                continue
            if w.date == today and todays is None and workout_status(w, today) == "today":
                todays = workout_dict(w, today)
            elif w.date == today + timedelta(days=1) and tomorrows is None:
                tomorrows = workout_dict(w, today)
    out = []
    if todays:
        out.append((today, todays))
    if tomorrows:
        out.append((today + timedelta(days=1), tomorrows))
    out += [(today, None), (today + timedelta(days=1), None)]
    return out


@bp.get("")
@login_required
@limiter.limit("60 per minute")
def get_weather():
    _require_enabled()
    user = current_user()
    loc = _location(user.profile)
    if loc is None:
        return jsonify({"location": None, "days": [], "advice": None, "attribution": ATTRIBUTION})
    shaped = _fetch(wx.forecast, loc["lat"], loc["lon"])
    now_loc = wx.location_now(shaped)
    advice = wx.advice(shaped, _candidates(user, now_loc.date()), now_loc)
    return jsonify({
        "location": loc,
        "timezone": shaped["timezone"],
        "now": now_loc.strftime("%Y-%m-%dT%H:%M"),
        "days": shaped["days"][:2],
        "advice": advice,
        "attribution": ATTRIBUTION,
    })
