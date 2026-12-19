"""The Forge: bodyweight-first program, focus switching, trials, level swaps and daily steps."""

from __future__ import annotations

from collections import Counter
from datetime import UTC, date, datetime, timedelta

import pytest

from rebelrun.extensions import db
from rebelrun.models import PlannedWorkout, StepDay, User
from rebelrun.services import forge
from rebelrun.services import steps as steps_svc
from rebelrun.services.gamification import compute_state, user_today


def put(client, url, json):
    return client.c.put(url, json=json, headers={"X-CSRF-Token": client.csrf() or ""})


def the_user() -> User:
    return db.session.scalar(db.select(User))


def go_forge(client, **settings):
    r = put(client, "/api/forge/settings", {"focus": "bodyweight", **settings})
    assert r.status_code == 200, r.json
    return r.json


def now_iso(minutes_ago: int = 40) -> str:
    return (datetime.now(UTC) - timedelta(minutes=minutes_ago)).isoformat()


# --------------------------------------------------------------------------- pure program logic


def test_ladders_are_six_rungs_with_jumps_only_at_the_top():
    for pattern, rungs in forge.LADDERS.items():
        assert len(rungs) == forge.MAX_LEVEL, pattern
        for i, ex in enumerate(rungs, start=1):
            assert not ex["jump"] or i == forge.MAX_LEVEL
            if ex["jump"]:
                quiet = forge.exercise_for(pattern, i, jumps=False)
                assert not quiet["jump"] and quiet["code"] != ex["code"]


@pytest.mark.parametrize("code", list(forge.ROUTINES))
@pytest.mark.parametrize("minutes", forge.MINUTES)
def test_sessions_fit_the_chosen_length(code, minutes):
    lv = forge.levels_of(None)
    for week in (1, 2, 3):
        steps = forge.timeline(code, lv, minutes=minutes, block_week=week)
        total = sum(s["seconds"] for s in steps)
        assert abs(total - minutes * 60) <= 6 * 60, (code, minutes, week, total)
        assert steps[0]["type"] == "warmup" and steps[-1]["type"] == "cooldown"
        assert steps[-2]["type"] != "rest"
    light = forge.timeline(code, lv, minutes=minutes, block_week=4)
    assert light[0]["rounds"] <= forge.timeline(code, lv, minutes=minutes, block_week=3)[0]["rounds"]


def test_work_steps_offer_easier_and_harder_variants():
    lv = {p: 1 for p in forge.PATTERNS}
    steps = forge.timeline("forge_full_a", lv)
    work = [s for s in steps if s["type"] == "work"]
    assert all(s["easier"] is None for s in work)
    assert all(s["harder"]["level"] == 2 for s in work)
    lv6 = {p: 6 for p in forge.PATTERNS}
    quiet = forge.timeline("forge_lower", lv6, jumps=False)
    assert not any(forge.LADDERS[s["pattern"]][5]["code"] == s["exercise"] for s in quiet
                   if s["type"] == "work" and forge.LADDERS[s["pattern"]][5]["jump"])


def test_trial_levels_and_monthly_steps():
    lv = forge.trial_levels(pushup_variant="knee", pushups=12, squats=28, plank_sec=50)
    assert lv["push"] == 3 and lv["squat"] == 3 and lv["core"] == 3 and lv["side"] == 2
    assert forge.trial_levels(pushup_variant="full", pushups=30, squats=70, plank_sec=240)["push"] == 6
    assert forge.trial_levels(pushup_variant="wall", pushups=3, squats=5, plank_sec=5)["push"] == 1
    current = {p: 2 for p in forge.PATTERNS}
    jump = {p: 6 for p in forge.PATTERNS}
    assert forge.apply_trial(current, jump, baseline=True) == jump
    assert set(forge.apply_trial(current, jump, baseline=False).values()) == {3}
    assert set(forge.apply_trial(current, {p: 1 for p in forge.PATTERNS}, baseline=False).values()) == {1}


def test_generator_schedule_trials_and_runs():
    start = date(2027, 1, 6)  # a Wednesday
    items = forge.generate(start=start, end=start + timedelta(weeks=12), anchor=date(2027, 1, 4), days=4, runs=2,
                           minutes=30, ability="returning", baseline_due=True)
    kinds = Counter(w["kind"] for w in items)
    assert kinds["trial"] >= 3
    assert items[0]["date"] >= start
    first_trial = next(w for w in items if w["kind"] == "trial")
    assert first_trial["structure"]["baseline"] is True and first_trial["date"] == date(2027, 1, 7)
    monthly = [w for w in items if w["kind"] == "trial" and not w["structure"]["baseline"]]
    assert all(w["structure"]["block"] >= 1 for w in monthly)
    assert all(forge.block_position(date(2027, 1, 4), w["date"])[1] == 4 for w in monthly)
    for w in items:
        assert w["phase"] == "forge" and w["target_distance_km"] is None
    # No day is double-booked, and each week has 4 Forge days and 2 runs.
    assert len({w["date"] for w in items}) == len(items)
    full_week = [w for w in items if date(2027, 1, 11) <= w["date"] <= date(2027, 1, 17)]
    assert Counter(w["kind"] for w in full_week) == {"strength": 4, "runwalk": 2}
    with pytest.raises(ValueError):
        forge.generate(start=start, end=start, anchor=start, days=6, runs=0, minutes=30, ability="base", baseline_due=False)


def test_step_goal_rules():
    assert forge.initial_step_goal([]) == 6000
    assert forge.initial_step_goal([5200, 6100, 4800, 7000]) == 6000
    assert forge.initial_step_goal([20000] * 10) == 12000
    assert forge.initial_step_goal([1000] * 10) == 4000
    assert forge.review_step_goal(6000, [6500] * 5 + [100, 100]) == (6500, "up")
    assert forge.review_step_goal(6000, [100] * 6 + [9000]) == (5500, "down")
    assert forge.review_step_goal(6000, [6500] * 3 + [100] * 4) == (6000, "hold")
    assert forge.review_step_goal(6000, [100] * 3) == (6000, "hold")  # too little data
    assert forge.review_step_goal(12000, [20000] * 7) == (12000, "up")


# --------------------------------------------------------------------------- focus switching


def test_switch_to_bodyweight_and_back(auth_client):
    auth_client.make_plan(race_date="auto")
    state = auth_client.get("/api/forge").json
    assert state["focus"] == "marathon" and state["settings"] == {"days": 4, "runs": 2, "minutes": 30, "jumps": True}

    data = go_forge(auth_client, days=3, runs=2, minutes=40)
    assert data["focus"] == "bodyweight" and data["block"]["number"] == 1
    assert data["next_trial"] is not None and data["next_trial"]["title"] == "Baseline Trial"
    assert auth_client.get("/api/auth/me").json["profile"]["training_focus"] == "bodyweight"

    plan = auth_client.get("/api/plan").json
    today = date.fromisoformat(auth_client.get("/api/dashboard").json["today"])
    future = [w for w in plan["workouts"] if w["date"] >= today.isoformat()]
    assert future and all(w["phase"] == "forge" and w["planet"] == "forge" for w in future)
    assert not any(w["kind"] in ("long", "race", "tempo", "intervals") for w in future)
    assert plan["summary"]["focus"] == "bodyweight" and "phase_targets" in plan["summary"]
    assert any(ph["phase"] == "forge" for ph in plan["summary"]["phases"])
    dash = auth_client.get("/api/dashboard").json
    assert dash["focus"] == "bodyweight"
    assert dash["plan"]["planet"]["code"] in ("forge", "dunerra")

    # Changing the shape regenerates the future but keeps the block anchor.
    anchor = the_user().profile.forge_start
    assert go_forge(auth_client, days=5, runs=1)["settings"]["days"] == 5
    assert the_user().profile.forge_start == anchor

    back = put(auth_client, "/api/forge/settings", {"focus": "marathon"})
    assert back.status_code == 200, back.json
    assert back.json["focus"] == "marathon"
    plan2 = auth_client.get("/api/plan").json
    assert plan2["id"] != plan["id"] and plan2["summary"]["focus"] == "marathon"
    assert any(w["kind"] == "race" for w in plan2["workouts"])


def test_settings_validation_and_guards(auth_client):
    assert put(auth_client, "/api/forge/settings", {"focus": "bodyweight"}).status_code == 409  # no plan yet
    auth_client.make_plan(race_date="auto")
    assert put(auth_client, "/api/forge/settings", {"days": 5, "runs": 3}).status_code == 400
    assert put(auth_client, "/api/forge/settings", {"minutes": 25}).status_code == 400
    assert put(auth_client, "/api/forge/settings", {"days": 1}).status_code == 400
    assert put(auth_client, "/api/forge/settings", {"focus": "yoga"}).status_code == 400
    # Settings can be changed while on the marathon plan without touching it.
    r = put(auth_client, "/api/forge/settings", {"days": 2, "jumps": False})
    assert r.status_code == 200 and r.json["settings"]["jumps"] is False and r.json["focus"] == "marathon"


def test_switching_back_needs_enough_weeks(auth_client):
    race = (date.today() + timedelta(weeks=9)).isoformat()
    auth_client.make_plan(race_date=race)
    go_forge(auth_client)
    p = the_user().profile
    plan = db.session.scalar(db.select(PlannedWorkout)).plan
    plan.race_date = user_today(the_user()) + timedelta(weeks=5)
    db.session.commit()
    assert p.training_focus == "bodyweight"
    r = put(auth_client, "/api/forge/settings", {"focus": "marathon"})
    assert r.status_code == 400 and r.json["error"] == "race_too_close"
    assert auth_client.get("/api/forge").json["marathon"]["can_switch_back"] is False


def test_done_missions_and_runs_survive_the_switch(auth_client):
    plan = auth_client.make_plan(race_date="auto")
    today = date.fromisoformat(auth_client.get("/api/dashboard").json["today"])
    past = [w for w in plan["workouts"] if w["date"] < today.isoformat()]
    go_forge(auth_client)
    after = auth_client.get("/api/plan").json["workouts"]
    assert [w["id"] for w in after if w["date"] < today.isoformat()] == [w["id"] for w in past]


# --------------------------------------------------------------------------- sessions, levels, trials


def test_forge_session_completes_the_mission_and_earns_xp(auth_client):
    auth_client.make_plan(race_date="auto")
    go_forge(auth_client)
    w = db.session.scalar(db.select(PlannedWorkout).filter_by(kind="strength").filter(PlannedWorkout.phase == "forge")
                          .order_by(PlannedWorkout.date))
    code = w.structure["routine"]
    r = auth_client.get(f"/api/forge/routines/{code}?workout_id={w.id}")
    assert r.status_code == 200
    assert r.json["routine"]["program"] == "forge" and r.json["routine"]["block_week"] == w.structure["block_week"]
    work = [s for s in r.json["steps"] if s["type"] == "work"]
    assert work and {"pattern", "level", "easier", "harder"} <= set(work[0])
    assert auth_client.get("/api/forge/routines/nope").status_code == 404

    # A classic routine can't complete a Forge mission.
    bad = auth_client.post("/api/sessions", json={"routine": "strength_a", "started_at": now_iso(), "duration_sec": 1500,
                                                  "workout_id": w.id})
    assert bad.status_code == 400
    s = auth_client.post("/api/sessions", json={"routine": code, "level": 5, "started_at": now_iso(),
                                                "duration_sec": 1800, "rpe": 6, "workout_id": w.id})
    assert s.status_code == 201, s.json
    assert s.json["session"]["program"] == "forge"
    reward = s.json["reward"]
    assert reward["xp_gained"] >= 60 + 100  # mission XP + "Into the Forge"
    assert any(a["code"] == "forge_first" for a in reward["unlocked"])
    db.session.refresh(w)
    assert w.status == "done"
    assert auth_client.get("/api/sessions").json["counts"]["forge"] == 1
    # Classic routines still cap at level 3.
    assert auth_client.post("/api/sessions", json={"routine": "strength_a", "level": 4, "started_at": now_iso(10),
                                                   "duration_sec": 900}).status_code == 400


def test_level_swaps_persist(auth_client):
    r = auth_client.patch("/api/forge/levels", json={"pattern": "push", "level": 4})
    assert r.status_code == 200
    push = next(lv for lv in r.json["levels"] if lv["pattern"] == "push")
    assert push["level"] == 4 and push["exercise"]["name"] == "Push-up" and len(push["ladder"]) == 6
    assert auth_client.patch("/api/forge/levels", json={"pattern": "push", "level": 7}).status_code == 400
    assert auth_client.patch("/api/forge/levels", json={"pattern": "biceps", "level": 2}).status_code == 400
    assert the_user().profile.forge_levels["push"] == 4


def test_trials_set_levels_and_reward(auth_client):
    auth_client.make_plan(race_date="auto")
    go_forge(auth_client)
    trial_w = db.session.scalar(db.select(PlannedWorkout).filter_by(kind="trial").order_by(PlannedWorkout.date))
    body = {"started_at": now_iso(), "pushup_variant": "full", "pushups": 8, "squats": 30, "plank_sec": 50,
            "recovery_hr": 112, "workout_id": trial_w.id, "client_id": "6a3a2f48-8d73-4bb4-9a51-0d3d0c1e0001"}
    r = auth_client.post("/api/forge/trials", json=body)
    assert r.status_code == 201, r.json
    assert r.json["trial"]["baseline"] is True
    lv = {x["pattern"]: x["level"] for x in r.json["levels"]}
    assert lv["push"] == 4 and lv["squat"] == 3
    codes = {a["code"] for a in r.json["reward"]["unlocked"]}
    assert {"trial_first", "floor_pilot"} <= codes
    assert r.json["reward"]["xp_gained"] >= 100
    db.session.refresh(trial_w)
    assert trial_w.status == "done"
    # Replays are idempotent.
    again = auth_client.post("/api/forge/trials", json=body)
    assert again.status_code == 200 and again.json["duplicate"] is True

    # A later trial moves each level by one rung at most.
    r2 = auth_client.post("/api/forge/trials", json={**body, "client_id": None, "workout_id": None, "squats": 60,
                                                     "plank_sec": 200, "pushups": 30})
    assert r2.status_code == 201
    lv2 = {x["pattern"]: x["level"] for x in r2.json["levels"]}
    assert lv2["push"] == 5 and lv2["squat"] == 4
    assert "trial_level_up" in {a["code"] for a in r2.json["reward"]["unlocked"]}
    assert r2.json["reward"]["xp_gained"] >= 200  # badge, but no second trial XP within three weeks

    # Deleting the latest trial undoes its level changes.
    d = auth_client.delete(f"/api/forge/trials/{r2.json['trial']['id']}")
    assert d.status_code == 200
    assert {x["pattern"]: x["level"] for x in d.json["levels"]} == lv
    assert len(auth_client.get("/api/forge/trials").json["trials"]) == 1

    bad = {**body, "client_id": None, "pushup_variant": "one-arm"}
    assert auth_client.post("/api/forge/trials", json=bad).status_code == 400
    assert auth_client.post("/api/forge/trials", json={**body, "client_id": None, "squats": 500}).status_code == 400
    run_w = db.session.scalar(db.select(PlannedWorkout).filter_by(kind="runwalk"))
    assert auth_client.post("/api/forge/trials", json={**body, "client_id": None, "workout_id": run_w.id}).status_code == 400


def test_forge_weeks_count_toward_streaks(auth_client):
    auth_client.make_plan(race_date="auto")
    go_forge(auth_client)
    user = the_user()
    today = user_today(user)
    workouts = db.session.scalars(db.select(PlannedWorkout).filter(PlannedWorkout.phase == "forge")).all()
    week = [w for w in workouts if w.date - today <= timedelta(days=13)]
    for w in week:
        if w.kind in ("strength", "trial"):
            w.status = "done"
    db.session.commit()
    state = compute_state(user, today=max(w.date for w in week) + timedelta(days=8))
    forge_weeks = [wk for wk in state["weeks"] if wk["evaluated"]]
    assert forge_weeks and all(wk["missions"] > 0 for wk in forge_weeks)


def test_dashboard_suggests_the_forge_session(auth_client):
    auth_client.make_plan(race_date="auto")
    go_forge(auth_client)
    user = the_user()
    today = user_today(user)
    w = db.session.scalar(db.select(PlannedWorkout).filter_by(kind="strength").filter(PlannedWorkout.phase == "forge"))
    for other in db.session.scalars(db.select(PlannedWorkout).filter_by(date=today)).all():
        if other.id != w.id:
            other.date = today + timedelta(days=60)
    w.date = today
    db.session.commit()
    dash = auth_client.get("/api/dashboard").json
    sug = dash["session_suggestion"]
    assert sug and sug["workout_id"] == w.id and sug["routine"]["program"] == "forge"
    assert dash["week"]["forge_planned"] >= 1


def test_liberated_planets_are_kept_when_switching(auth_client):
    plan = auth_client.make_plan(race_date="auto")
    user = the_user()
    first = [w for w in plan["workouts"] if w["phase"] == plan["workouts"][0]["phase"]]
    state_before = compute_state(user)
    go_forge(auth_client)
    db.session.expire_all()
    state_after = compute_state(user)
    # Nothing was done yet: switching must not hand out a liberation for a truncated planet.
    assert not any(c.startswith("liberated_") for c in state_after["unlocked_codes"])
    assert state_before["xp"] == state_after["xp"]
    assert first


# --------------------------------------------------------------------------- daily steps


def test_steps_goal_and_rewards(auth_client):
    today = date.fromisoformat(auth_client.get("/api/dashboard").json["today"])
    assert auth_client.get("/api/steps").json["goal"] is None
    assert auth_client.get("/api/dashboard").json["steps"] is None
    days = [{"date": (today - timedelta(days=i)).isoformat(), "steps": 7000} for i in range(1, 15)]
    r = auth_client.post("/api/steps/import", json={"days": days})
    assert r.status_code == 200, r.json
    assert r.json["goal"] == 7500  # median + 500
    assert all(d["goal"] is None for d in r.json["days"])  # history before the goal earns nothing
    assert r.json["average_7"] == 7000

    t = put(auth_client, f"/api/steps/{today.isoformat()}", {"steps": 8000})
    assert t.status_code == 200
    assert t.json["today"]["hit"] is True and t.json["streak"]["current"] == 1
    assert t.json["reward"]["xp_gained"] == 5
    assert t.json["today"]["source"] == "manual"

    assert put(auth_client, f"/api/steps/{(today + timedelta(days=1)).isoformat()}", {"steps": 10}).status_code == 400
    assert put(auth_client, f"/api/steps/{(today - timedelta(days=90)).isoformat()}", {"steps": 10}).status_code == 400
    assert put(auth_client, "/api/steps/yesterday", {"steps": 10}).status_code == 400
    assert put(auth_client, f"/api/steps/{today.isoformat()}", {"steps": -1}).status_code == 400
    assert auth_client.get("/api/dashboard").json["steps"]["today"]["steps"] == 8000

    s = auth_client.patch("/api/steps/settings", json={"goal": 9000})
    assert s.status_code == 200 and s.json["goal"] == 9000 and s.json["auto"] is False
    assert s.json["today"]["hit"] is False
    s = auth_client.patch("/api/steps/settings", json={"auto": True})
    assert s.json["auto"] is True and s.json["next_review"]
    d = auth_client.delete(f"/api/steps/{today.isoformat()}")
    assert d.status_code == 200 and d.json["today"]["steps"] is None
    assert auth_client.delete(f"/api/steps/{today.isoformat()}").status_code == 404


def test_step_goal_weekly_review_and_badges(app, auth_client):
    user = the_user()
    p = user.profile
    start = date(2027, 3, 1)
    p.steps_goal, p.steps_goal_set_on, p.steps_goal_started = 6000, start, start
    for i in range(7):
        user.step_days.append(StepDay(date=start + timedelta(days=i), steps=16000, goal=6000, source="health"))
    db.session.commit()
    assert steps_svc.refresh_goal(user, start + timedelta(days=7)) == "up"
    assert p.steps_goal == 6500
    state = compute_state(user, today=start + timedelta(days=7))
    assert {"steps_streak_7", "steps_week_100k"} <= set(state["unlocked_codes"])
    step_xp = sum(e["amount"] for e in state["recent_xp"] if e["reason"] == "steps")
    assert step_xp <= 25  # five paid days a week at most


def test_steps_and_forge_are_private(client, other_client):
    client.register()
    client.make_plan(race_date="auto")
    go_forge(client)
    t = client.post("/api/forge/trials", json={"started_at": now_iso(), "pushup_variant": "knee", "pushups": 10,
                                               "squats": 20, "plank_sec": 30})
    trial_id = t.json["trial"]["id"]
    today = client.get("/api/dashboard").json["today"]
    put(client, f"/api/steps/{today}", {"steps": 5000})
    other_client.register(email="other@example.com")
    assert other_client.delete(f"/api/forge/trials/{trial_id}").status_code == 404
    assert other_client.get("/api/forge/trials").json["trials"] == []
    assert other_client.get("/api/steps").json["days"] == []
    assert other_client.delete(f"/api/steps/{today}").status_code == 404
    w = db.session.scalar(db.select(PlannedWorkout).filter_by(kind="trial"))
    r = other_client.post("/api/forge/trials", json={"started_at": now_iso(), "pushup_variant": "knee", "pushups": 1,
                                                     "squats": 1, "plank_sec": 1, "workout_id": w.id})
    assert r.status_code == 400
    exported = client.get("/api/account/export").json
    assert exported["forge"]["trials"] and exported["steps"]["days"]


def test_endpoints_require_login(client):
    for url in ("/api/forge", "/api/forge/trials", "/api/steps", "/api/forge/routines/forge_full_a"):
        assert client.get(url).status_code == 401
