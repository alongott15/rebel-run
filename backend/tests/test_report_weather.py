"""Weekly mission report and heat-aware run timing (Open-Meteo is faked; tests never touch the network)."""

from __future__ import annotations

import math
from datetime import UTC, date, datetime, time, timedelta

import pytest

from rebelrun.extensions import db
from rebelrun.models import BodyEntry, PlannedWorkout, User
from rebelrun.services import lore
from rebelrun.services import report as report_svc
from rebelrun.services import weather as wx
from rebelrun.services.gamification import monday_of


def put(client, url, json):
    return client.c.put(url, json=json, headers={"X-CSRF-Token": client.csrf() or ""})


def user_by_email(email: str) -> User:
    return db.session.scalar(db.select(User).filter_by(email=email))


@pytest.fixture(autouse=True)
def _fresh_weather_cache():
    wx.clear_cache()
    yield
    wx.clear_cache()


# --------------------------------------------------------------------------- weekly report


def _report_ready(client, email="pilot@example.com"):
    """Enlisted five weeks ago, with the plan shifted so its first week is the latest report week."""
    client.make_plan(race_date="auto")
    user = user_by_email(email)
    user.created_at = datetime.now(UTC).replace(tzinfo=None) - timedelta(days=35)
    latest = report_svc.latest_week(report_svc.now_local(user))
    workouts = list(db.session.scalars(db.select(PlannedWorkout).filter_by(user_id=user.id)))
    shift = latest - monday_of(min(w.date for w in workouts))
    for w in workouts:
        w.date = w.date + shift
    db.session.commit()
    return user, latest


def test_report_waits_for_the_first_sunday(auth_client):
    r = auth_client.get("/api/report/week")
    assert r.status_code == 200
    body = r.json
    if body["report"] is None:  # enlisted this week: the first report arrives on Sunday evening
        assert date.fromisoformat(body["first_report_on"]).weekday() == 6
    assert auth_client.get("/api/dashboard").json["report"] is None or body["report"] is not None


def test_report_sums_up_the_week_and_looks_ahead(auth_client):
    user, latest = _report_ready(auth_client)
    run_mission = db.session.scalar(
        db.select(PlannedWorkout)
        .filter(PlannedWorkout.user_id == user.id, PlannedWorkout.date >= latest,
                PlannedWorkout.date <= latest + timedelta(days=6), PlannedWorkout.kind.in_(lore.RUN_KINDS))
        .order_by(PlannedWorkout.date)
    )
    assert run_mission is not None
    started = datetime.combine(run_mission.date, time(7, 0), tzinfo=UTC)
    km = run_mission.target_distance_km or 3.0
    secs = run_mission.target_duration_sec or 1800
    r = auth_client.log_run(km=km, sec=secs, started=started, workout_id=run_mission.id)
    assert r.status_code == 201, r.json

    teaser = auth_client.get("/api/dashboard").json["report"]
    assert teaser["start"] == latest.isoformat()
    assert teaser["seen"] is False
    assert teaser["headline"] in {"Flawless week", "Sector cleared", "Partial progress", "Regroup week", "Quiet week"}

    rep = auth_client.get("/api/report/week").json["report"]
    assert rep["start"] == latest.isoformat()
    assert rep["end"] == (latest + timedelta(days=6)).isoformat()
    assert rep["runs"]["logged"] == 1
    assert rep["runs"]["km"] == pytest.approx(km, abs=0.01)
    assert rep["runs"]["completed"] == 1
    assert rep["runs"]["planned"] >= 1
    assert rep["xp"] > 0
    assert any(b["code"] == "first_steps" for b in rep["badges"])
    assert 2 <= len(rep["lines"]) <= 4
    assert rep["lines"][0].startswith("This week: 1 run")
    assert rep["next_week"]["missions"] > 0
    assert rep["next_start"] is None  # nothing newer than the latest report
    assert rep["prev_start"] == (latest - timedelta(days=7)).isoformat()
    assert rep["speaker"] in {p["ally"] for p in lore.PLANETS}

    # Opening it marks it seen; the dashboard card then shows it as read.
    csrf = {"X-CSRF-Token": auth_client.csrf()}
    r = auth_client.c.post("/api/report/seen", json={"start": latest.isoformat()}, headers=csrf)
    assert r.status_code == 200 and r.json["seen"] == latest.isoformat()
    assert auth_client.get("/api/dashboard").json["report"]["seen"] is True
    assert auth_client.get(f"/api/report/week?start={latest.isoformat()}").json["report"]["seen"] is True
    # Marking an older week never moves the marker back.
    older = (latest - timedelta(days=7)).isoformat()
    assert auth_client.c.post("/api/report/seen", json={"start": older}, headers=csrf).json["seen"] == latest.isoformat()


def test_report_weeks_are_validated(auth_client):
    user, latest = _report_ready(auth_client)
    for bad in ((latest + timedelta(days=1)).isoformat(), (latest + timedelta(days=7)).isoformat(),
                (report_svc.earliest_week(user) - timedelta(days=7)).isoformat(), "2026-13-01", "nope"):
        r = auth_client.get(f"/api/report/week?start={bad}")
        assert r.status_code == 400, bad
        assert r.json["error"] == "invalid_date"
    csrf = {"X-CSRF-Token": auth_client.csrf()}
    r = auth_client.c.post("/api/report/seen", json={"start": (latest + timedelta(days=7)).isoformat()}, headers=csrf)
    assert r.status_code == 400
    r = auth_client.c.post("/api/report/seen", json={"start": latest.isoformat(), "extra": 1}, headers=csrf)
    assert r.status_code == 400


def test_trend_only_pilots_get_a_direction_without_numbers(auth_client):
    user, latest = _report_ready(auth_client)
    p = user.profile
    p.body_enabled = True
    p.body_display = "trend"
    for i, kg in enumerate([90.0, 89.8, 89.6, 89.0, 88.6]):
        db.session.add(BodyEntry(user_id=user.id, date=latest - timedelta(days=9) + timedelta(days=3 * i), weight_kg=kg))
    db.session.commit()
    body = auth_client.get("/api/report/week").json["report"]["body"]
    assert body["direction"] == "down"
    assert body["change_kg"] is None
    p.body_display = "numbers"
    db.session.commit()
    assert auth_client.get("/api/report/week").json["report"]["body"]["change_kg"] < 0


def test_reports_stay_with_their_owner(auth_client, other_client):
    _report_ready(auth_client)
    latest = report_svc.latest_week(report_svc.now_local(user_by_email("pilot@example.com")))
    auth_client.log_run(km=4, sec=1500, started=datetime.combine(latest + timedelta(days=1), time(7), tzinfo=UTC))
    other_client.register(email="other@example.com")
    other = user_by_email("other@example.com")
    other.created_at = datetime.now(UTC).replace(tzinfo=None) - timedelta(days=35)
    db.session.commit()
    rep = other_client.get("/api/report/week").json["report"]
    assert rep["runs"]["logged"] == 0
    assert rep["headline"] == "Quiet week"
    assert other_client.get("/api/dashboard").json["report"] is None  # an empty week isn't announced
    assert other_client.get("/api/report/week").status_code == 200
    assert other.profile.report_seen is None


def test_report_requires_login(client):
    assert client.get("/api/report/week").status_code == 401


def test_forge_weeks_are_narrated_by_the_forgemaster(auth_client):
    user, _ = _report_ready(auth_client)
    user.profile.training_focus = "bodyweight"
    db.session.commit()
    assert auth_client.get("/api/report/week").json["report"]["speaker"] == report_svc.FORGE_SPEAKER


def test_headlines_follow_the_score():
    assert report_svc.headline_for(None, 0) == "Quiet week"
    assert report_svc.headline_for(1.0, 4) == "Flawless week"
    assert report_svc.headline_for(0.85, 4) == "Sector cleared"
    assert report_svc.headline_for(0.5, 4) == "Partial progress"
    assert report_svc.headline_for(0.1, 4) == "Regroup week"


def test_latest_week_opens_on_sunday_evening():
    sunday = datetime(2026, 12, 20, 16, 59)
    assert report_svc.latest_week(sunday) == date(2026, 12, 7)
    assert report_svc.latest_week(sunday.replace(hour=17)) == date(2026, 12, 14)
    assert report_svc.latest_week(datetime(2026, 12, 21, 8, 0)) == date(2026, 12, 14)


# --------------------------------------------------------------------------- weather


class FakeOpenMeteo:
    """Answers geocoding and forecast URLs; feels-like peaks at 34°C at 14:00 local and is 18°C at dawn."""

    def __init__(self, peak: float = 34.0, low: float = 18.0, offset: int = 7200):
        self.urls: list[str] = []
        self.peak, self.low, self.offset = peak, low, offset
        self.fail = False

    def feels(self, hour: int) -> float:
        return round(self.low + (self.peak - self.low) * max(0.0, math.cos((hour - 14) / 9 * math.pi / 2)), 1)

    def __call__(self, url: str):
        if self.fail:
            raise wx.WeatherError(503, "weather_unavailable", "down")
        self.urls.append(url)
        if "/search?" in url:
            return {"results": [
                {"name": "Tel Aviv", "latitude": 32.08088, "longitude": 34.78057, "country": "Israel",
                 "admin1": "Tel Aviv District", "country_code": "IL"},
                {"name": "Tel Aviv Port", "latitude": 32.1, "longitude": 34.77, "country": "Israel"},
                {"name": "broken"},
            ]}
        local_now = datetime.now(UTC).replace(tzinfo=None) + timedelta(seconds=self.offset)
        days = [(local_now.date() + timedelta(days=i)).isoformat() for i in range(3)]
        times, temps, feels, hum, uv = [], [], [], [], []
        for d in days:
            for h in range(24):
                times.append(f"{d}T{h:02d}:00")
                f = self.feels(h)
                feels.append(f)
                temps.append(f - 1)
                hum.append(55)
                uv.append(8 if 10 <= h <= 15 else 1)
        return {
            "timezone": "Asia/Jerusalem", "utc_offset_seconds": self.offset,
            "hourly": {"time": times, "temperature_2m": temps, "apparent_temperature": feels,
                       "relative_humidity_2m": hum, "uv_index": uv},
            "daily": {"time": days, "sunrise": [f"{d}T05:40" for d in days], "sunset": [f"{d}T16:45" for d in days]},
        }


@pytest.fixture
def fake_weather(monkeypatch):
    fake = FakeOpenMeteo()
    monkeypatch.setattr(wx, "_get_json", fake)
    return fake


def test_place_search_rounds_coordinates_and_caches(auth_client, fake_weather):
    assert auth_client.get("/api/weather/places?q=T").status_code == 400
    assert auth_client.get("/api/weather/places?q=" + "x" * 61).status_code == 400
    r = auth_client.get("/api/weather/places?q=tel%20aviv")
    assert r.status_code == 200
    places = r.json["places"]
    assert places[0] == {"name": "Tel Aviv", "region": "Tel Aviv District, Israel",
                         "label": "Tel Aviv, Tel Aviv District, Israel", "lat": 32.08, "lon": 34.78, "country_code": "IL"}
    assert len(places) == 2  # the malformed result is dropped
    assert r.json["attribution"]["name"] == "Open-Meteo.com"
    assert fake_weather.urls[0].startswith("https://geocoding.test/v1/search?name=tel+aviv")
    auth_client.get("/api/weather/places?q=Tel%20Aviv")
    assert len(fake_weather.urls) == 1  # cached, case-insensitively


def test_location_is_validated_rounded_and_private(auth_client, fake_weather, other_client):
    assert put(auth_client, "/api/weather/location", {"name": "Tel Aviv", "lat": 91, "lon": 34}).status_code == 400
    assert put(auth_client, "/api/weather/location", {"name": "<script>", "lat": 32, "lon": 34}).status_code == 400
    assert put(auth_client, "/api/weather/location", {"name": "X", "lat": 32, "lon": 34, "gps": 1}).status_code == 400
    r = put(auth_client, "/api/weather/location", {"name": "Tel Aviv", "lat": 32.08537, "lon": 34.78168})
    assert r.status_code == 200
    assert r.json["location"] == {"name": "Tel Aviv", "lat": 32.09, "lon": 34.78}
    assert auth_client.get("/api/dashboard").json["weather"] == {"name": "Tel Aviv"}
    assert auth_client.get("/api/auth/me").json["profile"]["weather_city"] == "Tel Aviv"
    export = auth_client.get("/api/account/export")
    assert '"weather_location"' in export.get_data(as_text=True)

    auth_client.get("/api/weather")
    forecast_url = fake_weather.urls[-1]
    assert "latitude=32.09" in forecast_url and "longitude=34.78" in forecast_url
    assert "32.085" not in forecast_url

    other_client.register(email="other@example.com")
    assert other_client.get("/api/weather").json["location"] is None
    assert other_client.get("/api/dashboard").json["weather"] is None

    assert auth_client.delete("/api/weather/location").json["location"] is None
    assert auth_client.get("/api/dashboard").json["weather"] is None
    assert auth_client.get("/api/weather/location").json["location"] is None


def test_forecast_finds_the_cool_window(auth_client, fake_weather):
    assert auth_client.get("/api/weather").json["location"] is None
    put(auth_client, "/api/weather/location", {"name": "Tel Aviv", "lat": 32.08, "lon": 34.78})
    r = auth_client.get("/api/weather")
    assert r.status_code == 200, r.json
    body = r.json
    assert body["attribution"]["url"] == "https://open-meteo.com/"
    assert len(body["days"]) == 2
    assert all(wx.FIRST_HOUR <= h["hour"] <= wx.LAST_HOUR for h in body["days"][0]["hours"])
    adv = body["advice"]
    assert adv is not None
    now_hour = int(body["now"][11:13])
    if adv["is_today"]:
        assert adv["window"]["start_hour"] > now_hour
    # It never picks the midday peak while cooler hours remain.
    assert adv["window"]["start_hour"] not in (13, 14, 15) or now_hour >= 13
    assert adv["level"] in {"ok", "warm", "hot", "danger"}
    assert adv["sunrise"] == "05:40"
    # A second request inside 30 minutes is served from the cache.
    n = len(fake_weather.urls)
    auth_client.get("/api/weather")
    assert len(fake_weather.urls) == n


def test_weather_errors_and_switch(auth_client, fake_weather, app):
    put(auth_client, "/api/weather/location", {"name": "Tel Aviv", "lat": 32.08, "lon": 34.78})
    fake_weather.fail = True
    r = auth_client.get("/api/weather")
    assert r.status_code == 503 and r.json["error"] == "weather_unavailable"
    app.config["WEATHER_ENABLED"] = False
    try:
        assert auth_client.get("/api/weather").status_code == 404
        assert auth_client.get("/api/weather/places?q=Haifa").status_code == 404
        assert auth_client.get("/api/dashboard").json["weather"] is None
    finally:
        app.config["WEATHER_ENABLED"] = True


def test_weather_requires_login(client):
    assert client.get("/api/weather").status_code == 401
    assert client.get("/api/weather/places?q=Haifa").status_code == 401


def test_best_window_and_levels():
    hours = [{"hour": h, "temp": 30.0, "feels": 30.0 + (h % 3), "humidity": 50, "uv": 2.0} for h in range(5, 23)]
    w = wx.best_window(hours, 45, after_hour=None)
    assert w["start_hour"] == 6 and w["feels_max"] == 30.0  # 6 % 3 == 0, earliest coolest hour
    assert wx.best_window(hours, 45, after_hour=6)["start_hour"] == 9
    # Every three-hour block holds a 32°C hour, so the earliest one wins.
    long_block = wx.best_window(hours, 130, after_hour=None)
    assert (long_block["start"], long_block["end"], long_block["feels_max"]) == ("05:00", "08:00", 32.0)
    assert wx.best_window(hours, 45, after_hour=22) is None
    assert [wx.level_for(f) for f in (20, 25, 30, 33)] == ["ok", "warm", "hot", "danger"]
    assert wx.run_minutes(None) == wx.DEFAULT_RUN_MIN
    assert wx.run_minutes({"target_duration_sec": 3600}) == 60
    assert wx.run_minutes({"target_distance_km": 32}) == 240
    assert wx.run_minutes({"target_distance_km": 1}) == 20


def test_dangerous_heat_says_move_it_indoors():
    now = datetime(2026, 7, 20, 4, 30)
    day = now.date().isoformat()
    shaped = {"days": [{"date": day, "sunrise": "05:40", "sunset": "19:50",
                        "hours": [{"hour": h, "temp": 33.0, "feels": 35.0, "humidity": 40, "uv": 9.0} for h in range(5, 23)]}],
              "utc_offset_seconds": 0, "timezone": "UTC"}
    adv = wx.advice(shaped, [(now.date(), {"id": "w1", "title": "Long run", "kind": "long", "target_duration_sec": 5400})], now)
    assert adv["level"] == "danger"
    assert "indoors" in adv["tips"][0]
    assert adv["mission"] == {"id": "w1", "title": "Long run", "kind": "long"}
    assert adv["minutes"] == 90
    assert any("in the dark" in t for t in adv["tips"])  # 05:00 start, sunrise 05:40


def test_comfortable_days_prefer_daylight():
    hours = [{"hour": h, "temp": 15.0, "feels": 14.0 + (h - 5) * 0.5, "humidity": 60, "uv": 1.0} for h in range(5, 23)]
    w = wx.best_window(hours, 45, after_hour=None, daylight=("06:35", "16:45"))
    assert w["start"] == "07:00" and w["dark"] is False  # 05:00 and 06:00 are cooler but dark
    hot = [{**h, "feels": h["feels"] + 15} for h in hours]
    w = wx.best_window(hot, 45, after_hour=None, daylight=("06:35", "16:45"))
    assert w["start"] == "05:00" and w["dark"] is True  # in real heat, the coolest hour wins
