"""Weekly mission report: a Sunday-evening transmission that looks back at the week and ahead to the next.

Everything here is derived from data the pilot already logged; nothing is stored except the Monday of
the last report they opened (so the dashboard can stop announcing it).
"""

from __future__ import annotations

from datetime import date, datetime, timedelta
from typing import Any

from ..extensions import db
from ..models import PlannedWorkout, User
from . import lore
from . import recovery as recovery_svc
from .body import trend_points
from .gamification import compute_state, local_datetime, monday_of, user_tz, workout_status

# The report for a week opens on its Sunday at 17:00 local time; before that, last week's is the latest.
REPORT_HOUR = 17
DEFAULT_SPEAKER = "vela"
FORGE_SPEAKER = "brakka"
WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]


def now_local(user: User) -> datetime:
    return datetime.now(user_tz(user))


def latest_week(now: datetime) -> date:
    today = now.date()
    monday = monday_of(today)
    if today.weekday() == 6 and now.hour >= REPORT_HOUR:
        return monday
    return monday - timedelta(days=7)


def earliest_week(user: User) -> date:
    return monday_of(local_datetime(user, user.created_at).date()) if user.created_at else date(2020, 1, 6)


def _is_forge(w: PlannedWorkout) -> bool:
    return (w.structure or {}).get("type") == "forge"


def _workouts(user: User, start: date, end: date) -> list[PlannedWorkout]:
    return list(
        db.session.scalars(
            db.select(PlannedWorkout)
            .filter(PlannedWorkout.user_id == user.id, PlannedWorkout.date >= start, PlannedWorkout.date <= end)
            .order_by(PlannedWorkout.date)
        )
    )


def speaker_for(user: User, workouts: list[PlannedWorkout]) -> str:
    """Brakka narrates bodyweight-first weeks; otherwise the ally of the week's planet."""
    if (user.profile.training_focus or "marathon") == "bodyweight":
        return FORGE_SPEAKER
    for w in workouts:
        planet = lore.PLANET_BY_PHASE.get(w.phase)
        if planet:
            return planet["ally"]
    return DEFAULT_SPEAKER


def headline_for(score: float | None, planned: int) -> str:
    if not planned or score is None:
        return "Quiet week"
    if score >= 1.0:
        return "Flawless week"
    if score >= 0.8:
        return "Sector cleared"
    if score >= 0.4:
        return "Partial progress"
    return "Regroup week"


def _week_entry(state: dict[str, Any], start: date) -> dict[str, Any] | None:
    return next((w for w in state["weeks"] if w["start"] == start.isoformat()), None)


def _has_activity(user: User, start: date, end: date) -> bool:
    def within(d: date) -> bool:
        return start <= d <= end

    return (
        any(within(r.local_date) for r in user.runs)
        or any(within(s.local_date) for s in user.training_sessions)
        or any(within(t.date) for t in user.trials)
        or any(within(c.date) for c in user.checkins)
        or any(within(s.date) for s in user.step_days)
        or any(within(e.date) for e in user.body_entries)
    )


def teaser(user: User, state: dict[str, Any], now: datetime) -> dict[str, Any] | None:
    """Small dashboard card for the latest report, built from the already computed game state."""
    start = latest_week(now)
    if start < earliest_week(user):
        return None
    end = start + timedelta(days=6)
    entry = _week_entry(state, start)
    if entry is None and not _has_activity(user, start, end):
        return None
    seen_on = user.profile.report_seen
    return {
        "start": start.isoformat(),
        "end": end.isoformat(),
        "headline": headline_for(entry["score"] if entry else None, entry["missions"] if entry else 0),
        "speaker": speaker_for(user, _workouts(user, start, end)),
        "seen": bool(seen_on and seen_on >= start),
    }


def _body(user: User, start: date, end: date) -> dict[str, Any] | None:
    p = user.profile
    if not p.body_enabled:
        return None
    entries = [e for e in user.body_entries if e.date <= end]
    weigh_ins = sum(1 for e in entries if e.date >= start)
    points = trend_points(entries)
    before = [pt for pt in points if pt.date < start]
    if not weigh_ins or not before:
        return {"weigh_ins": weigh_ins, "direction": None, "change_kg": None}
    change = points[-1].trend - before[-1].trend
    direction = "flat" if abs(change) < 0.1 else ("down" if change < 0 else "up")
    # Trend-only pilots never see numbers, not even in the report.
    return {"weigh_ins": weigh_ins, "direction": direction,
            "change_kg": None if p.body_display == "trend" else round(change, 1)}


def _next_week(user: User, start: date, today: date) -> dict[str, Any]:
    items = _workouts(user, start, start + timedelta(days=6))
    runs = [w for w in items if w.kind in lore.RUN_KINDS]
    forge = [w for w in items if _is_forge(w)]
    key = next((w for w in items if w.kind in ("race", "trial")), None) or next(
        (w for w in items if w.kind == "long"), None)
    first = next((w for w in items if workout_status(w, today) in ("today", "upcoming")), None)

    def brief(w: PlannedWorkout | None) -> dict[str, Any] | None:
        if w is None:
            return None
        return {"id": w.id, "date": w.date.isoformat(), "kind": w.kind, "title": w.title,
                "target_distance_km": w.target_distance_km, "weekday": WEEKDAYS[w.date.weekday()]}

    return {
        "start": start.isoformat(),
        "missions": len(items),
        "runs": len(runs),
        "km_planned": round(sum(w.target_distance_km or 0 for w in runs), 1),
        "forge": len(forge),
        "trial": any(w.kind == "trial" for w in items),
        "first": brief(first),
        "key": brief(key),
    }


def build(user: User, start: date, now: datetime) -> dict[str, Any]:
    """The full report for the week starting on Monday `start`."""
    today = now.date()
    end = start + timedelta(days=6)
    state = compute_state(user, today, with_events=True)
    workouts = _workouts(user, start, end)
    statuses = {w.id: workout_status(w, today) for w in workouts}

    run_ms = [w for w in workouts if w.kind in lore.RUN_KINDS]
    forge_ms = [w for w in workouts if _is_forge(w)]
    classic_ms = [w for w in workouts if w.kind == "strength" and not _is_forge(w)]
    trial_ms = [w for w in workouts if w.kind == "trial"]

    runs = [r for r in user.runs if start <= r.local_date <= end]
    km = sum(r.distance_m for r in runs) / 1000
    sessions = [s for s in user.training_sessions if start <= s.local_date <= end]
    trials = sorted((t for t in user.trials if start <= t.date <= end), key=lambda t: t.date)
    checkins = [c for c in user.checkins if start <= c.date <= end]
    step_days = [s for s in user.step_days if start <= s.date <= end]

    entry = _week_entry(state, start)
    score = entry["score"] if entry else None
    planned = entry["missions"] if entry else 0

    lo = datetime.combine(start, datetime.min.time())
    hi = lo + timedelta(days=7)
    # Run and session events are stored in UTC; that's close enough to the local week for a summary.
    xp_week = sum(e["amount"] for e in state["events"] if lo <= e["at"] < hi)
    badges = [
        {k: lore.ACHIEVEMENT_BY_CODE[code][k] for k in ("code", "name", "desc", "tier", "glyph")}
        for code, at in sorted(state["unlocked_at"].items(), key=lambda kv: kv[1])
        if lo <= at < hi
    ]

    missed = [w for w in workouts if statuses[w.id] == "missed"]
    report: dict[str, Any] = {
        "start": start.isoformat(),
        "end": end.isoformat(),
        "complete": now >= datetime.combine(end + timedelta(days=1), datetime.min.time(), tzinfo=now.tzinfo),
        "prev_start": (start - timedelta(days=7)).isoformat() if start > earliest_week(user) else None,
        "next_start": (start + timedelta(days=7)).isoformat() if start + timedelta(days=7) <= latest_week(now) else None,
        "focus": user.profile.training_focus or "marathon",
        "speaker": speaker_for(user, workouts),
        "headline": headline_for(score, planned),
        "sector": {"score": score, "missions": planned,
                   "cleared": bool(score is not None and planned and score >= 0.8),
                   "flawless": bool(score is not None and planned and score >= 1.0)},
        "runs": {
            "planned": len(run_ms),
            "completed": sum(1 for w in run_ms if statuses[w.id] == "completed"),
            "partial": sum(1 for w in run_ms if statuses[w.id] == "partial"),
            "missed": sum(1 for w in run_ms if statuses[w.id] == "missed"),
            "logged": len(runs),
            "km": round(km, 2),
            "km_planned": round(sum(w.target_distance_km or 0 for w in run_ms), 1),
            "seconds": sum(r.duration_sec for r in runs),
            "longest_km": round(max((r.distance_m for r in runs), default=0) / 1000, 2),
        },
        "forge": {
            "planned": len(forge_ms),
            "done": sum(1 for w in forge_ms if statuses[w.id] == "done"),
            "missed": sum(1 for w in forge_ms if statuses[w.id] == "missed"),
        },
        "strength_missions": {"planned": len(classic_ms),
                              "done": sum(1 for w in classic_ms if statuses[w.id] == "done")},
        "trials": [
            {"date": t.date.isoformat(), "baseline": t.baseline, "pushup_variant": t.pushup_variant,
             "pushups": t.pushups, "squats": t.squats, "plank_sec": t.plank_sec}
            for t in trials
        ],
        "trial_planned": bool(trial_ms),
        "sessions": {
            "strength": sum(1 for s in sessions if s.kind == "strength"),
            "mobility": sum(1 for s in sessions if s.kind == "mobility"),
            "minutes": round(sum(s.duration_sec for s in sessions) / 60),
        },
        "steps": _steps(user, step_days),
        "body": _body(user, start, end),
        "medbay": {
            "checkins": len(checkins),
            "readiness": round(sum(recovery_svc.readiness(c) for c in checkins) / len(checkins)) if checkins else None,
            "red_days": sum(1 for c in checkins if recovery_svc.level(c) == "red"),
        },
        "xp": xp_week,
        "badges": badges,
        "missed": len(missed),
        "next_week": _next_week(user, start + timedelta(days=7), today),
        "seen": bool(user.profile.report_seen and user.profile.report_seen >= start),
    }
    report["lines"] = _lines(report)
    return report


def _steps(user: User, rows: list[Any]) -> dict[str, Any] | None:
    if not rows:
        return None
    total = sum(r.steps for r in rows)
    return {
        "days": len(rows),
        "total": total,
        "average": round(total / len(rows)),
        "on_goal": sum(1 for r in rows if r.goal and r.steps >= r.goal),
        "goal": user.profile.steps_goal,
    }


def _fmt_km(km: float) -> str:
    return f"{km:.1f}".rstrip("0").rstrip(".")


def _lines(r: dict[str, Any]) -> list[str]:
    """Two to four short sentences in the narrator's voice: what happened, a highlight, a tip, what's next."""
    out: list[str] = []
    runs, forge = r["runs"], r["forge"]
    parts = []
    if runs["logged"]:
        parts.append(f"{runs['logged']} run{'s' if runs['logged'] != 1 else ''} for {_fmt_km(runs['km'])} km")
    if forge["planned"]:
        parts.append(f"{forge['done']} of {forge['planned']} Forge sessions")
    elif r["sessions"]["strength"] or r["sessions"]["mobility"]:
        n = r["sessions"]["strength"] + r["sessions"]["mobility"]
        parts.append(f"{n} guided session{'s' if n != 1 else ''}")
    if parts:
        out.append("This week: " + " and ".join(parts) + ".")
    elif r["sector"]["missions"]:
        out.append("No missions flown this week. The plan is still here when you are.")
    else:
        out.append("A quiet week on the logbook.")

    if r["badges"]:
        names = ", ".join(b["name"] for b in r["badges"][:2])
        out.append(f"New insignia: {names}.")
    elif r["trials"]:
        t = r["trials"][-1]
        what = "Baseline set" if t["baseline"] else "Trial logged"
        out.append(f"{what}: {t['pushups']} push-ups, {t['squats']} squats, {t['plank_sec']} s plank.")
    elif runs["longest_km"] >= 1:
        out.append(f"Longest run: {_fmt_km(runs['longest_km'])} km.")
    elif r["steps"] and r["steps"]["on_goal"]:
        out.append(f"Step goal hit on {r['steps']['on_goal']} of {r['steps']['days']} days.")

    if r["medbay"]["red_days"] >= 2:
        out.append("Two or more red med-bay days. Guard your sleep and keep easy days easy.")
    elif r["missed"]:
        out.append("Missed missions stay missed. Don't stack them into next week; just fly the next one.")

    nxt = r["next_week"]
    if nxt["key"]:
        k = nxt["key"]
        out.append(f"Next week's key mission: {k['title']} on {k['weekday']}.")
    elif nxt["missions"]:
        out.append(f"Next week: {nxt['missions']} mission{'s' if nxt['missions'] != 1 else ''} on the board.")
    return out[:4]
