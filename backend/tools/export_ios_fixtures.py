"""Capture real API responses as JSON fixtures for the iOS unit tests.

    cd backend && python tools/export_ios_fixtures.py ../ios/RebelRunTests/Fixtures
"""

from __future__ import annotations

import json
import math
import sys
from datetime import UTC, date, datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tests"))

from conftest import ApiClient  # noqa: E402

from rebelrun import create_app  # noqa: E402
from rebelrun.extensions import db  # noqa: E402
from rebelrun.models import User  # noqa: E402
from rebelrun.services import weather as wx  # noqa: E402
from test_report_weather import FakeOpenMeteo  # noqa: E402


def main(out_dir: str) -> None:
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    app = create_app("testing")
    with app.app_context():
        db.create_all()
        c = ApiClient(app)

        def save(name: str, resp) -> dict:
            assert resp.status_code < 300, (name, resp.status_code, resp.json)
            (out / f"{name}.json").write_text(json.dumps(resp.json, indent=1, sort_keys=True) + "\n")
            return resp.json

        user = c.register(name="Fixture Pilot")
        # Enlisted five weeks ago, so a weekly report exists.
        pilot = db.session.scalar(db.select(User))
        pilot.created_at = pilot.created_at - timedelta(days=35)
        db.session.commit()
        wx._get_json = FakeOpenMeteo()  # never call the real weather service from a fixture run
        (out / "user.json").write_text(json.dumps(user, indent=1, sort_keys=True) + "\n")
        save("auth_config", c.get("/api/auth/config"))
        race = (date.today() + timedelta(weeks=30)).isoformat()
        save("plan_preview", c.post("/api/plan/preview", json={"race_date": race, "ability": "returning",
                                                                "days_per_week": 4, "long_run_day": 5}))
        c.post("/api/plan", json={"race_date": race, "ability": "returning", "days_per_week": 4,
                                  "long_run_day": 5, "goal_time_sec": 4 * 3600 + 30 * 60,
                                  "recent_5k_sec": 32 * 60})
        save("plan", c.get("/api/plan"))
        start = datetime.now(UTC) - timedelta(hours=2)
        # A curved loop (straight lines get simplified away by the server).
        pts = [[32.08 + 0.003 * math.sin(i / 19), 34.78 + 0.003 * math.cos(i / 19), i * 4000] for i in range(120)]
        save("run_save", c.post("/api/runs", json={
            "started_at": start.isoformat(), "distance_km": 1.3, "duration_sec": 480, "source": "gps",
            "rpe": 4, "notes": "Fixture run", "segments": [pts[:60], pts[60:]],
        }))
        c.log_run(km=6.2, sec=2300, started=start - timedelta(days=2))
        runs = save("runs", c.get("/api/runs?limit=100"))
        save("run_detail", c.get(f"/api/runs/{runs['runs'][0]['id']}"))
        save("checkin", c.c.put("/api/checkins/today", json={"sleep": 4, "soreness": 2, "energy": 4, "pain": False},
                                headers={"X-CSRF-Token": c.csrf() or ""}))
        # Weight journey: opt in, five weeks of weigh-ins, a goal, a guided session.
        c.c.put("/api/body/settings", json={"enabled": True, "height_cm": 178, "birth_year": 1992, "sex": "male"},
                headers={"X-CSRF-Token": c.csrf() or ""})
        today = date.today()
        weights = [{"date": (today - timedelta(days=d)).isoformat(),
                    "weight_kg": round(84.5 - (35 - d) * 0.06 + (0.4 if d % 3 == 0 else -0.2), 1)} for d in range(35, 0, -1)]
        c.post("/api/body/entries/import", json={"entries": weights})
        c.c.put("/api/body/settings", json={"goal_weight_kg": 78, "goal_rate_kg_week": 0.4},
                headers={"X-CSRF-Token": c.csrf() or ""})
        save("weigh_in", c.post("/api/body/entries", json={"weight_kg": 82.3}))
        save("body", c.get("/api/body"))
        save("routines", c.get("/api/sessions/routines"))
        save("routine_detail", c.get("/api/sessions/routines/strength_a?level=1"))
        save("session_save", c.post("/api/sessions", json={
            "routine": "nimbara_flow", "started_at": (datetime.now(UTC) - timedelta(minutes=20)).isoformat(),
            "duration_sec": 900, "rpe": 3,
        }))
        save("training_sessions", c.get("/api/sessions"))
        save("weather_places", c.get("/api/weather/places?q=Tel%20Aviv"))
        save("weather_location", c.c.put("/api/weather/location", json={"name": "Tel Aviv", "lat": 32.08, "lon": 34.78},
                                         headers={"X-CSRF-Token": c.csrf() or ""}))
        save("weather", c.get("/api/weather"))
        save("dashboard", c.get("/api/dashboard"))
        save("report", c.get("/api/report/week"))
        save("game", c.get("/api/game"))
        save("stats", c.get("/api/stats"))
        save("hangar", c.get("/api/hangar"))
        save("spotify_status", c.get("/api/spotify/status"))
        save("sessions", c.get("/api/auth/sessions"))
        # The Forge: daily steps, the bodyweight-first switch, a baseline trial and a session timeline.
        csrf = {"X-CSRF-Token": c.csrf() or ""}
        c.post("/api/steps/import", json={"days": [
            {"date": (today - timedelta(days=d)).isoformat(), "steps": 5200 + d * 310} for d in range(10, 0, -1)
        ]})
        save("steps", c.c.put(f"/api/steps/{today.isoformat()}", json={"steps": 8400}, headers=csrf))
        save("forge_pitch", c.get("/api/forge"))
        save("forge_switch", c.c.put("/api/forge/settings", json={"focus": "bodyweight", "days": 3, "runs": 2,
                                                                  "minutes": 30, "jumps": False}, headers=csrf))
        save("trial_result", c.post("/api/forge/trials", json={
            "client_id": "7f0c2a52-6d1e-4a8e-9a43-1f2b3c4d5e6f",
            "started_at": (datetime.now(UTC) - timedelta(minutes=30)).isoformat(),
            "pushup_variant": "knee", "pushups": 14, "squats": 31, "plank_sec": 52, "recovery_hr": 112,
        }))
        save("forge", c.get("/api/forge"))
        save("forge_routine", c.get("/api/forge/routines/forge_lower"))
        save("dashboard_forge", c.get("/api/dashboard"))
        print("wrote", len(list(out.glob("*.json"))), "fixtures to", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "../ios/RebelRunTests/Fixtures")
