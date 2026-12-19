"""Broken object-level authorization (IDOR) checks: users can never touch each other's data."""


def test_users_cannot_access_each_others_data(client, other_client):
    client.register("a@example.com", name="A")
    plan_a = client.make_plan(race_date="auto")
    run_a = client.log_run(km=5).json["run"]
    workout_a = plan_a["workouts"][3]
    session_a = client.get("/api/auth/sessions").json["sessions"][0]

    other_client.register("b@example.com", name="B")
    other_client.make_plan(race_date="auto")

    assert other_client.get(f"/api/runs/{run_a['id']}").status_code == 404
    assert other_client.patch(f"/api/runs/{run_a['id']}", json={"notes": "pwned"}).status_code == 404
    assert other_client.delete(f"/api/runs/{run_a['id']}").status_code == 404
    assert other_client.get(f"/api/workouts/{workout_a['id']}").status_code == 404
    assert other_client.patch(f"/api/workouts/{workout_a['id']}", json={"status": "skipped"}).status_code == 404
    assert other_client.delete(f"/api/auth/sessions/{session_a['id']}").status_code == 404
    # Linking your run to someone else's mission is refused.
    r = other_client.log_run(km=5, workout_id=workout_a["id"])
    assert r.status_code == 404

    # Lists only ever show your own items.
    assert other_client.get("/api/runs").json["runs"] == []
    assert client.get(f"/api/runs/{run_a['id']}").json["notes"] is None
    assert client.get("/api/auth/me").status_code == 200


def test_forge_trials_and_steps_stay_with_their_owner(client, other_client):
    from datetime import UTC, datetime, timedelta

    def put(c, url, json):
        return c.c.put(url, json=json, headers={"X-CSRF-Token": c.csrf() or ""})

    client.register("a@example.com", name="A")
    client.make_plan(race_date="auto")
    assert put(client, "/api/forge/settings", {"focus": "bodyweight"}).status_code == 200
    forge_a = client.get("/api/forge").json
    trial_mission = forge_a["next_trial"]
    session_mission = forge_a["next_session"]
    started = (datetime.now(UTC) - timedelta(minutes=30)).isoformat()
    trial = {"started_at": started, "pushup_variant": "knee", "pushups": 10, "squats": 25, "plank_sec": 40,
             "client_id": "a1a1a1a1-0000-4000-8000-000000000001"}
    trial_a = client.post("/api/forge/trials", json=trial).json["trial"]
    day = client.get("/api/steps").json["today"]["date"]
    assert put(client, f"/api/steps/{day}", {"steps": 9100}).status_code == 200

    other_client.register("b@example.com", name="B")
    other_client.make_plan(race_date="auto")
    # Someone else's trial mission can't be completed, and their trial can't be deleted.
    r = other_client.post("/api/forge/trials", json={**trial, "workout_id": trial_mission["id"]})
    assert r.status_code == 400
    assert other_client.delete(f"/api/forge/trials/{trial_a['id']}").status_code == 404
    # The same client id from another account is a new trial, not a "duplicate" of A's.
    mine = other_client.post("/api/forge/trials", json=trial)
    assert mine.status_code == 201 and mine.json["duplicate"] is False
    # Another pilot's session mission doesn't change your routine.
    r = other_client.get(f"/api/forge/routines/{session_mission['routine']['code']}?workout_id={session_mission['id']}")
    assert r.status_code == 200
    # Steps, trials and levels are per account.
    assert other_client.get("/api/steps").json["today"]["steps"] is None
    assert [t["id"] for t in other_client.get("/api/forge/trials").json["trials"]] == [mine.json["trial"]["id"]]
    assert client.get("/api/steps").json["today"]["steps"] == 9100
    assert len(client.get("/api/forge/trials").json["trials"]) == 1
