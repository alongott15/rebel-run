"""Heat-aware run timing from Open-Meteo (free, no key; "Weather data by Open-Meteo.com" must be shown).

Privacy: the pilot picks a city (never GPS). Only that city's coordinates, rounded to two decimals
(about 1 km), are stored and sent to Open-Meteo, and the request comes from this server, so the
pilot's own IP address never reaches the weather service.
"""

from __future__ import annotations

import json
import math
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import UTC, date, datetime, timedelta
from typing import Any

from flask import current_app

TIMEOUT = 6
FORECAST_TTL = 30 * 60
PLACES_TTL = 24 * 60 * 60
MAX_CACHE = 256
FIRST_HOUR, LAST_HOUR = 5, 22   # hours shown and considered for a run
DEFAULT_RUN_MIN = 45
MIN_PER_KM_ESTIMATE = 7.5

# Apparent ("feels like") temperature bands, in °C, for the best window.
WARM_AT, HOT_AT, DANGER_AT = 24, 28, 32

_cache: dict[tuple[Any, ...], tuple[float, Any]] = {}
_lock = threading.Lock()


class WeatherError(Exception):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def clear_cache() -> None:
    with _lock:
        _cache.clear()


def _cached(key: tuple[Any, ...], ttl: int, fetch) -> Any:
    now = time.monotonic()
    with _lock:
        hit = _cache.get(key)
        if hit and now - hit[0] < ttl:
            return hit[1]
    value = fetch()
    with _lock:
        if len(_cache) >= MAX_CACHE:
            for k, _ in sorted(_cache.items(), key=lambda kv: kv[1][0])[: MAX_CACHE // 4]:
                _cache.pop(k, None)
        _cache[key] = (now, value)
    return value


def _get_json(url: str) -> Any:
    """Minimal HTTPS GET returning parsed JSON."""
    if not url.startswith(("https://", "http://127.0.0.1", "http://localhost")):
        raise WeatherError(500, "bad_url", "Refusing to call a non-HTTPS weather URL.")
    req = urllib.request.Request(url, headers={"Accept": "application/json", "User-Agent": "RebelRun/1.0"})  # noqa: S310
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:  # noqa: S310  # nosec B310 - scheme checked above
            return json.loads(resp.read())
    except (urllib.error.URLError, TimeoutError, OSError, ValueError) as exc:
        raise WeatherError(503, "weather_unavailable", "The weather service didn't answer. Try again in a moment.") from exc


def round_coord(v: float) -> float:
    return round(float(v), 2)


# --------------------------------------------------------------------------- places


def search_places(query: str) -> list[dict[str, Any]]:
    q = " ".join(query.split())
    base = current_app.config["GEOCODING_API_BASE"]

    def fetch() -> Any:
        params = urllib.parse.urlencode({"name": q, "count": 6, "language": "en", "format": "json"})
        return _get_json(f"{base}/search?{params}")

    data = _cached(("places", q.lower()), PLACES_TTL, fetch)
    out = []
    for r in (data or {}).get("results") or []:
        try:
            lat, lon = round_coord(r["latitude"]), round_coord(r["longitude"])
            name = str(r["name"])[:80]
        except (KeyError, TypeError, ValueError):
            continue
        region = ", ".join(str(x)[:60] for x in (r.get("admin1"), r.get("country")) if x)
        out.append({"name": name, "region": region, "label": f"{name}, {region}" if region else name,
                    "lat": lat, "lon": lon, "country_code": str(r.get("country_code") or "")[:2]})
    return out[:6]


# --------------------------------------------------------------------------- forecast


def forecast(lat: float, lon: float) -> dict[str, Any]:
    lat, lon = round_coord(lat), round_coord(lon)
    base = current_app.config["WEATHER_API_BASE"]

    def fetch() -> Any:
        params = urllib.parse.urlencode({
            "latitude": f"{lat:.2f}", "longitude": f"{lon:.2f}",
            "hourly": "temperature_2m,apparent_temperature,relative_humidity_2m,uv_index",
            "daily": "sunrise,sunset", "timezone": "auto", "forecast_days": 3,
        })
        return _get_json(f"{base}/forecast?{params}")

    raw = _cached(("forecast", lat, lon), FORECAST_TTL, fetch)
    try:
        return _shape(raw)
    except (KeyError, TypeError, ValueError, IndexError) as exc:
        raise WeatherError(503, "weather_unavailable", "The weather service sent something unexpected.") from exc


def _num(v: Any) -> float | None:
    return None if v is None else round(float(v), 1)


def _shape(raw: dict[str, Any]) -> dict[str, Any]:
    hourly, daily = raw["hourly"], raw["daily"]
    days: dict[str, dict[str, Any]] = {}
    for i, d in enumerate(daily["time"]):
        days[d] = {"date": d, "sunrise": str(daily["sunrise"][i])[11:16], "sunset": str(daily["sunset"][i])[11:16],
                   "hours": []}
    for i, stamp in enumerate(hourly["time"]):
        d, hh = stamp[:10], int(stamp[11:13])
        if d not in days or not FIRST_HOUR <= hh <= LAST_HOUR:
            continue
        feels = _num(hourly["apparent_temperature"][i])
        temp = _num(hourly["temperature_2m"][i])
        if feels is None or temp is None:
            continue
        days[d]["hours"].append({
            "hour": hh, "temp": temp, "feels": feels,
            "humidity": None if hourly["relative_humidity_2m"][i] is None else int(hourly["relative_humidity_2m"][i]),
            "uv": _num(hourly["uv_index"][i]),
        })
    offset = int(raw.get("utc_offset_seconds") or 0)
    return {"timezone": str(raw.get("timezone") or "UTC")[:64], "utc_offset_seconds": offset,
            "days": [v for v in days.values() if v["hours"]]}


def location_now(shaped: dict[str, Any], now_utc: datetime | None = None) -> datetime:
    now_utc = now_utc or datetime.now(UTC)
    return (now_utc + timedelta(seconds=shaped["utc_offset_seconds"])).replace(tzinfo=None)


# --------------------------------------------------------------------------- advice


def level_for(feels: float) -> str:
    if feels < WARM_AT:
        return "ok"
    if feels < HOT_AT:
        return "warm"
    if feels < DANGER_AT:
        return "hot"
    return "danger"


def run_minutes(mission: dict[str, Any] | None) -> int:
    if not mission:
        return DEFAULT_RUN_MIN
    if mission.get("target_duration_sec"):
        minutes = mission["target_duration_sec"] / 60
    elif mission.get("target_distance_km"):
        minutes = mission["target_distance_km"] * MIN_PER_KM_ESTIMATE
    else:
        minutes = DEFAULT_RUN_MIN
    return int(min(max(minutes, 20), 240))


LEVEL_ORDER = {"ok": 0, "warm": 1, "hot": 2, "danger": 3}


def _minutes(hhmm: str) -> int:
    return int(hhmm[:2]) * 60 + int(hhmm[3:5])


def best_window(hours: list[dict[str, Any]], minutes: int, after_hour: int | None,
                daylight: tuple[str, str] | None = None) -> dict[str, Any] | None:
    """The start hour whose hottest hour (by feels-like) is the coolest; earlier wins ties.

    When a window is comfortable anyway, one in daylight beats a slightly cooler one in the dark.
    """
    span = max(1, math.ceil(minutes / 60))
    by_hour = {h["hour"]: h for h in hours}
    best: tuple[tuple[float, ...], dict[str, Any]] | None = None
    for start in range(FIRST_HOUR, LAST_HOUR - span + 2):
        if after_hour is not None and start <= after_hour:
            continue
        block = [by_hour.get(start + k) for k in range(span)]
        if any(b is None for b in block):
            continue
        feels = max(b["feels"] for b in block)
        uv = max((b["uv"] or 0) for b in block)
        level = level_for(feels)
        dark = False
        if daylight is not None:
            dark = start * 60 < _minutes(daylight[0]) or (start + span) * 60 > _minutes(daylight[1]) + 30
        key = (LEVEL_ORDER[level], 1 if (dark and level == "ok") else 0, feels, uv, start)
        if best is None or key < best[0]:
            best = (key, {
                "start": f"{start:02d}:00", "end": f"{(start + span) % 24:02d}:00", "start_hour": start,
                "feels_max": feels, "temp_max": max(b["temp"] for b in block), "uv_max": uv,
                "humidity_max": max((b["humidity"] or 0) for b in block), "dark": dark,
            })
    return best[1] if best else None


TEXT = {
    "ok": "Comfortable conditions in that window.",
    "warm": "Warm. Go early, carry water and run by effort, not pace.",
    "hot": "Hot. Run in the coolest window, expect a slower pace, drink before and after, and stop if you feel dizzy.",
    "danger": ("Dangerous heat even at the coolest hour. Move the run indoors, swap it for a Forge session, "
               "or keep it to a short easy jog."),
}


def advice(shaped: dict[str, Any], candidates: list[tuple[date, dict[str, Any] | None]],
           now_loc: datetime) -> dict[str, Any] | None:
    """Advice for the first candidate day (with its mission, if any) that still has a usable window."""
    days = {d["date"]: d for d in shaped["days"]}
    for day, mission in candidates:
        d = days.get(day.isoformat())
        if d is None:
            continue
        minutes = run_minutes(mission)
        after = now_loc.hour if day == now_loc.date() else None
        window = best_window(d["hours"], minutes, after, (d["sunrise"], d["sunset"]))
        if window is None:
            continue
        lvl = level_for(window["feels_max"])
        peak = max(d["hours"], key=lambda h: h["feels"])
        tips = [TEXT[lvl]]
        if window["dark"]:
            tips.append("That's in the dark: wear a light and something reflective.")
        if window["feels_max"] < 5:
            tips.append("Cold: layer up, cover your hands and warm up indoors first.")
        if window["uv_max"] >= 6:
            tips.append("UV is high then: sunscreen and a cap.")
        if window["humidity_max"] >= 70 and window["feels_max"] >= WARM_AT:
            tips.append("Humid air: sweat won't cool you as well, so ease off sooner.")
        if peak["feels"] >= HOT_AT and lvl in ("ok", "warm"):
            tips.append(f"Avoid {peak['hour']:02d}:00, when it feels like {round(peak['feels'])}°C.")
        return {
            "date": d["date"],
            "is_today": day == now_loc.date(),
            "mission": ({k: mission.get(k) for k in ("id", "title", "kind")} if mission else None),
            "minutes": minutes,
            "level": lvl,
            "window": window,
            "peak": {"hour": peak["hour"], "feels": peak["feels"]},
            "sunrise": d["sunrise"],
            "sunset": d["sunset"],
            "tips": tips,
        }
    return None
