"""Weight-loss journey: body settings, weigh-ins, trend, goal guardrails, fuel plan, guided sessions."""

from __future__ import annotations

from datetime import UTC, date, datetime, timedelta
from types import SimpleNamespace

import pytest

from rebelrun.extensions import db
from rebelrun.models import BodyEntry, PlannedWorkout, TrainingSession, User
from rebelrun.services import body as body_svc
from rebelrun.services import fuel as fuel_svc
from rebelrun.services import routines


def put(client, url, json):
    return client.c.put(url, json=json, headers={"X-CSRF-Token": client.csrf() or ""})


def enable(client, **extra):
    r = put(client, "/api/body/settings", {"enabled": True, **extra})
    assert r.status_code == 200, r.json
    return r.json


def weigh(client, kg, day=None):
    body = {"weight_kg": kg}
    if day is not None:
        body["date"] = day.isoformat()
    return client.post("/api/body/entries", json=body)


def the_user() -> User:
    return db.session.scalar(db.select(User))


# --------------------------------------------------------------------------- settings & weigh-ins


def test_off_by_default_and_requires_opt_in(auth_client):
    r = auth_client.get("/api/body")
    assert r.status_code == 200
    assert r.json["settings"]["enabled"] is False and r.json["fuel"] is None
    assert auth_client.get("/api/auth/me").json["profile"]["body_enabled"] is False
    assert weigh(auth_client, 80).status_code == 409
    assert auth_client.get("/api/dashboard").json["body"] is None


def test_settings_validation(auth_client):
    data = enable(auth_client, height_cm=178, birth_year=1990, sex="male", display="trend")
    assert data["settings"] == {"enabled": True, "display": "trend", "height_cm": 178, "birth_year": 1990,
                                "sex": "male", "goal_weight_kg": None, "goal_rate_kg_week": None}
    assert put(auth_client, "/api/body/settings", {"birth_year": datetime.now(UTC).year - 10}).status_code == 400
    assert put(auth_client, "/api/body/settings", {"height_cm": 90}).status_code == 400
    assert put(auth_client, "/api/body/settings", {"weight": 80}).status_code == 400  # unknown field
    # clearing a value with an explicit null
    assert put(auth_client, "/api/body/settings", {"sex": None}).json["settings"]["sex"] is None


def test_weigh_in_upserts_per_day_and_rejects_future(auth_client):
    enable(auth_client)
    r = weigh(auth_client, 82.4)
    assert r.status_code == 201 and r.json["reward"]["xp_gained"] >= 5
    r = weigh(auth_client, 82.0)  # same day: replaced, no extra XP
    assert r.json["reward"]["xp_gained"] == 0
    assert len(r.json["body"]["entries"]) == 1 and r.json["body"]["latest"]["weight_kg"] == 82.0
    assert weigh(auth_client, 82, date.today() + timedelta(days=3)).status_code == 400
    assert weigh(auth_client, 20).status_code == 400


def test_health_import_never_overrides_manual(auth_client):
    enable(auth_client)
    today = date.today()
    weigh(auth_client, 80.0, today)
    r = auth_client.post("/api/body/entries/import", json={"entries": [
        {"date": today.isoformat(), "weight_kg": 79.0},
        {"date": (today - timedelta(days=1)).isoformat(), "weight_kg": 80.4},
        {"date": (today + timedelta(days=5)).isoformat(), "weight_kg": 70.0},
    ]})
    assert r.status_code == 200 and r.json["imported"] == 1
    entries = {e["date"]: e for e in r.json["body"]["entries"]}
    assert entries[today.isoformat()]["weight_kg"] == 80.0 and entries[today.isoformat()]["source"] == "manual"
    assert entries[(today - timedelta(days=1)).isoformat()]["source"] == "health"


def test_entries_are_private(auth_client, other_client):
    enable(auth_client)
    eid = weigh(auth_client, 80).json["entry"]["id"]
    other_client.register(email="other@example.com")
    assert other_client.delete(f"/api/body/entries/{eid}").status_code == 404
    assert other_client.get("/api/body").json["entries"] == []
    assert auth_client.delete(f"/api/body/entries/{eid}").json["entries"] == []


# --------------------------------------------------------------------------- trend & goal guardrails


def _entries(weights: list[float], start: date) -> list[BodyEntry]:
    return [BodyEntry(date=start + timedelta(days=i), weight_kg=w) for i, w in enumerate(weights)]


def test_trend_smooths_noise_and_measures_rate():
    start = date(2026, 1, 1)
    noisy = [80 + (0.8 if i % 2 else -0.8) - 0.05 * i for i in range(28)]  # ±0.8 kg water swings, -0.35 kg/week
    pts = body_svc.trend_points(_entries(noisy, start))
    swings = [abs(p.trend - q.trend) for p, q in zip(pts[10:], pts[11:], strict=False)]
    assert max(swings) < 0.25  # the trend barely reacts to daily swings
    rate = body_svc.weekly_rate(pts, start + timedelta(days=27))
    assert rate is not None and -0.5 < rate < -0.2
    assert body_svc.weekly_rate(pts[:2], start + timedelta(days=1)) is None


def test_goal_guardrails(auth_client):
    enable(auth_client, height_cm=180)
    assert put(auth_client, "/api/body/settings", {"goal_weight_kg": 75}).json["error"] == "no_weigh_in"
    weigh(auth_client, 85)
    floor = body_svc.healthy_min_weight(180)  # BMI 18.5
    r = put(auth_client, "/api/body/settings", {"goal_weight_kg": floor - 1})
    assert r.status_code == 400 and "healthy" in r.json["message"] and "goal_weight_kg" in r.json["fields"]
    r = put(auth_client, "/api/body/settings", {"goal_weight_kg": 80, "goal_rate_kg_week": 0.75})
    assert r.status_code == 200  # 0.75 <= 1% of 85 kg
    r = put(auth_client, "/api/body/settings", {"goal_weight_kg": 90})
    assert r.status_code == 400  # above current weight
    ok = put(auth_client, "/api/body/settings", {"goal_weight_kg": 78, "goal_rate_kg_week": 0.4}).json
    assert ok["goal"]["to_go_kg"] == pytest.approx(7.0) and ok["goal"]["projected_date"]
    # lowering height below the goal's healthy floor is refused while the goal stands
    assert put(auth_client, "/api/body/settings", {"height_cm": 210}).status_code == 400
    assert put(auth_client, "/api/body/settings", {"goal_weight_kg": None}).json["goal"] is None


def test_rate_cap_is_one_percent_for_lighter_pilots():
    assert body_svc.max_rate(60) == 0.6 and body_svc.max_rate(120) == 0.75
    assert "goal_rate_kg_week" in body_svc.goal_problems(55, 0.7, 60, None)


# --------------------------------------------------------------------------- fuel plan


def _profile(**kw):
    base = {"height_cm": 180, "birth_year": 1996, "sex": "male", "goal_weight_kg": 75.0, "goal_rate_kg_week": 0.5}
    return SimpleNamespace(**{**base, **kw})


def _m(kind, phase="base", km=None, sec=None, status="planned"):
    return SimpleNamespace(kind=kind, phase=phase, target_distance_km=km, target_duration_sec=sec,
                           status=status, title=f"{kind} mission")


def _plan(**kw):
    args = {"profile": _profile(), "on": date(2026, 6, 10), "trend_kg": 80.0, "weekly_rate": -0.3, "phase": "base",
            "missions": [], "tomorrow": [], "runs": [], "sessions": [], "checkin": None, "checkin_level": None}
    args.update(kw)
    return fuel_svc.fuel_plan(**args)


def test_fuel_energy_math():
    p = _plan()  # rest day, base phase: 1780 kcal resting (Mifflin-St Jeor) x 1.3
    assert p["day_type"] == "rest" and p["precise"] is True
    assert p["maintenance_kcal"] == 2310
    assert p["deficit_kcal"] == 460  # min(0.5 kg/week = 550/day, 500, 20% of 2314)
    assert p["target_kcal"] == 1850 and p["protein_g"] == 145  # 1.8 g/kg on deficit days
    rough = _plan(profile=_profile(height_cm=None))
    assert rough["precise"] is False


def test_deficit_only_on_easy_and_rest_days():
    easy = _plan(missions=[_m("easy", km=8)])
    assert easy["day_type"] == "easy" and easy["deficit_kcal"] > 0 and easy["exercise_kcal"] == 640
    long_run = _plan(missions=[_m("long", km=24)])
    assert long_run["day_type"] == "boss" and long_run["deficit_kcal"] == 0 and long_run["deficit_paused"]
    quality = _plan(missions=[_m("tempo", km=10)])
    assert quality["deficit_kcal"] == 0
    load = _plan(tomorrow=[_m("long", km=24)])
    assert load["day_type"] == "load" and load["deficit_kcal"] == 0
    for phase in ("peak", "taper", "race"):
        assert _plan(phase=phase, missions=[_m("easy", phase=phase, km=6)])["deficit_kcal"] == 0
    skipped_long = _plan(missions=[_m("long", km=24, status="skipped")])
    assert skipped_long["day_type"] == "rest"


def test_deficit_guardrails():
    assert _plan(weekly_rate=-1.0)["deficit_kcal"] == 0  # > 1% of 80 kg a week
    red = SimpleNamespace(pain=False)
    assert _plan(checkin=red, checkin_level="red")["deficit_kcal"] == 0
    assert _plan(checkin=SimpleNamespace(pain=True), checkin_level="amber")["deficit_kcal"] == 0
    assert _plan(profile=_profile(goal_weight_kg=None))["deficit_kcal"] == 0
    assert _plan(trend_kg=74.0)["deficit_paused"].startswith("Goal reached")


def test_fuel_endpoint_follows_the_training_plan(auth_client):
    auth_client.make_plan(race_date="auto")
    enable(auth_client, height_cm=178, birth_year=1992, sex="female")
    weigh(auth_client, 72)
    put(auth_client, "/api/body/settings", {"goal_weight_kg": 68, "goal_rate_kg_week": 0.4})
    plan = auth_client.get("/api/plan").json
    today = date.today()
    long_day = next(w for w in plan["workouts"] if w["kind"] == "long" and date.fromisoformat(w["date"]) >= today
                    and (date.fromisoformat(w["date"]) - today).days <= 14)
    r = auth_client.get(f"/api/body/fuel?date={long_day['date']}")
    assert r.status_code == 200 and r.json["fuel"]["day_type"] == "boss" and r.json["fuel"]["deficit_kcal"] == 0
    eve = (date.fromisoformat(long_day["date"]) - timedelta(days=1)).isoformat()
    assert auth_client.get(f"/api/body/fuel?date={eve}").json["fuel"]["deficit_kcal"] == 0
    assert auth_client.get("/api/body/fuel?date=2000-01-01").status_code == 400
    dash = auth_client.get("/api/dashboard").json
    assert dash["body"]["fuel"]["date"] == today.isoformat() and dash["body"]["trend_kg"] == 72


# --------------------------------------------------------------------------- guided sessions


def test_routines_are_bodyweight_and_progress():
    for code, r in routines.ROUTINES.items():
        assert r["kind"] in ("strength", "mobility")
        for ex in r["exercises"]:
            assert ex in routines.EXERCISES, (code, ex)
    l1 = sum(s["seconds"] for s in routines.timeline("strength_a", 1))
    l3 = sum(s["seconds"] for s in routines.timeline("strength_a", 3))
    assert 10 * 60 <= l1 <= 20 * 60 and l3 > l1
    steps = routines.timeline("nimbara_flow")
    assert {s["side"] for s in steps if s["exercise"] == "low_lunge"} == {"left", "right"}
    assert routines.recommended_level(0) == 1 and routines.recommended_level(6) == 2 and routines.recommended_level(40) == 3
    assert routines.timeline("strength_a", 1)[-1]["type"] == "work"  # no trailing rest


def test_routine_endpoints(auth_client):
    r = auth_client.get("/api/sessions/routines")
    assert r.json["level"] == 1 and {x["code"] for x in r.json["routines"]} == set(routines.ROUTINES)
    r = auth_client.get("/api/sessions/routines/strength_b?level=2")
    assert r.json["routine"]["level"] == 2 and r.json["steps"][0]["type"] == "work"
    assert auth_client.get("/api/sessions/routines/nope").status_code == 404


def _session(client, routine="strength_a", days_ago=0, **kw):
    started = datetime.now(UTC) - timedelta(days=days_ago, minutes=30)
    body = {"routine": routine, "started_at": started.isoformat(), "duration_sec": 900, **kw}
    return client.post("/api/sessions", json=body)


def test_free_sessions_earn_xp_once_per_day(auth_client):
    r = _session(auth_client)
    assert r.status_code == 201 and r.json["reward"]["xp_gained"] == 30
    assert _session(auth_client).json["reward"]["xp_gained"] == 0  # second strength session that day
    assert _session(auth_client, "cooldown").json["reward"]["xp_gained"] == 15
    assert _session(auth_client, "nope").status_code == 400


def test_session_completes_strength_mission_and_delete_reverts(app, auth_client):
    auth_client.make_plan(race_date="auto")
    user = the_user()
    w = db.session.scalar(db.select(PlannedWorkout).filter_by(user_id=user.id, kind="strength").order_by(PlannedWorkout.date))
    run_w = db.session.scalar(db.select(PlannedWorkout).filter_by(user_id=user.id, kind="easy"))
    assert _session(auth_client, workout_id=run_w.id).status_code == 400
    assert _session(auth_client, "nimbara_flow", workout_id=w.id).status_code == 400
    r = _session(auth_client, workout_id=w.id, client_id="3f6c2a7e-1111-4c1d-9a55-123456789abc")
    assert r.status_code == 201 and r.json["reward"]["xp_gained"] == 30  # the mission's XP, not extra
    db.session.refresh(w)
    assert w.status == "done"
    dup = _session(auth_client, workout_id=w.id, client_id="3f6c2a7e-1111-4c1d-9a55-123456789abc")
    assert dup.json["duplicate"] is True
    assert auth_client.delete(f"/api/sessions/{r.json['session']['id']}").status_code == 200
    db.session.refresh(w)
    assert w.status == "planned"


def test_sessions_are_private(auth_client, other_client):
    sid = _session(auth_client).json["session"]["id"]
    other_client.register(email="other@example.com")
    assert other_client.delete(f"/api/sessions/{sid}").status_code == 404
    assert other_client.get("/api/sessions").json["sessions"] == []


# --------------------------------------------------------------------------- habit badges


def test_weigh_in_xp_cap_and_ledger_badge(auth_client):
    enable(auth_client)
    today = date.today()
    monday = today - timedelta(days=today.weekday())
    gained = [weigh(auth_client, 80, monday - timedelta(days=21 - d)).json["reward"]["xp_gained"] for d in range(5)]
    assert gained[:3] == [5, 5, 5] and gained[3] == 0  # max 3 XP-earning weigh-ins a week
    for week in (2, 1, 0):
        r = weigh(auth_client, 80, monday - timedelta(days=7 * week) if week else today)
    assert any(a["code"] == "ledger_4" for a in r.json["reward"]["unlocked"])


def test_steady_descent_rewards_safe_pace_only(app, auth_client):
    enable(auth_client)
    user = the_user()
    today = date.today()
    start = today - timedelta(days=today.weekday()) - timedelta(weeks=6)
    for d in range(42):
        user.body_entries.append(BodyEntry(date=start + timedelta(days=d), weight_kg=90 - 0.06 * d))  # ~0.4 kg/week
    db.session.commit()
    codes = auth_client.get("/api/game").json["unlocked_codes"]
    assert "steady_descent" in codes

    db.session.execute(db.delete(BodyEntry))
    for d in range(42):
        user.body_entries.append(BodyEntry(date=start + timedelta(days=d), weight_kg=90 - 0.3 * d))  # ~2 kg/week
    db.session.commit()
    assert "steady_descent" not in auth_client.get("/api/game").json["unlocked_codes"]


def test_fuelled_boss_and_strength_badges(app, auth_client):
    user = the_user()
    for i in range(12):
        user.training_sessions.append(TrainingSession(
            kind="strength", routine="strength_a", level=1, started_at=datetime(2026, 1, 1 + i, 7),
            local_date=date(2026, 1, 1 + i), duration_sec=900))
    db.session.commit()
    assert "reinforced_hull" in auth_client.get("/api/game").json["unlocked_codes"]

    r = auth_client.log_run(km=5.0, sec=1800, fueled=True)
    assert r.status_code == 201 and r.json["run"]["fueled"] is True
    rid = r.json["run"]["id"]
    assert auth_client.patch(f"/api/runs/{rid}", json={"fueled": False}).json["run"]["fueled"] is False


def test_export_includes_body_and_sessions(auth_client):
    enable(auth_client, height_cm=170)
    weigh(auth_client, 70)
    _session(auth_client, "rest_day_reset")
    data = auth_client.get("/api/account/export").json
    assert data["body"]["settings"]["height_cm"] == 170 and len(data["body"]["entries"]) == 1
    assert data["training_sessions"][0]["routine"] == "rest_day_reset"


def test_dashboard_suggests_a_session(auth_client):
    dash = auth_client.get("/api/dashboard").json
    s = dash["session_suggestion"]
    assert s is None or s["routine"]["code"] in routines.ROUTINES
    _session(auth_client, "rest_day_reset")
    after = auth_client.get("/api/dashboard").json["session_suggestion"]
    assert after is None or after["routine"]["kind"] == "strength"
