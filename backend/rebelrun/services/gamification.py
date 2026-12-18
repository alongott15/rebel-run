"""Gamification engine.

The game state is a *pure function* of the user's runs and missions, recomputed
on demand. That makes it impossible to double-award XP, and deleting or editing
a run automatically corrects XP, streaks and badges. New unlocks are found by
diffing the state before and after a change.

Anti-overtraining by design:
* XP per km is capped at 125% of the mission's planned distance, so running
  further than planned earns nothing extra.
* Weekly consistency (not daily streaks) is what's rewarded — rest days never
  break a streak.
* "Reactor heat" warns when the last 7 days jump far above the 4-week average.
"""

from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, datetime, time, timedelta
from typing import Any
from zoneinfo import ZoneInfo

from sqlalchemy.orm import selectinload

from ..extensions import db
from ..models import PlannedWorkout, Run, User, iso
from . import lore
from .geo import is_negative_split

COMPLETE_AT = 0.8
PARTIAL_AT = 0.4


def monday_of(d: date) -> date:
    return d - timedelta(days=d.weekday())


def user_tz(user: User) -> ZoneInfo:
    try:
        return ZoneInfo(user.profile.timezone if user.profile else "UTC")
    except Exception:  # noqa: BLE001 - invalid tz strings fall back to UTC
        return ZoneInfo("UTC")


def user_today(user: User) -> date:
    return datetime.now(user_tz(user)).date()


def local_datetime(user: User, utc_naive: datetime) -> datetime:
    return utc_naive.replace(tzinfo=ZoneInfo("UTC")).astimezone(user_tz(user))


def completion_ratio(w: PlannedWorkout, r: Run) -> float:
    if w.phase == "foundation" or not w.target_distance_km:
        if not w.target_duration_sec:
            return 1.0
        spent = max(r.duration_sec or 0, r.elapsed_sec or 0)
        return spent / w.target_duration_sec
    return (r.distance_m / 1000.0) / w.target_distance_km


def completion_status(ratio: float) -> str:
    if ratio >= COMPLETE_AT:
        return "completed"
    if ratio >= PARTIAL_AT:
        return "partial"
    return "attempted"


def workout_status(w: PlannedWorkout, today: date) -> str:
    """Display status for a mission."""
    if w.run is not None:
        return completion_status(completion_ratio(w, w.run))
    if w.status in ("done", "skipped"):
        return w.status
    if w.date < today:
        return "missed"
    if w.date == today:
        return "today"
    return "upcoming"


@dataclass
class _Acc:
    events: list[dict[str, Any]] = field(default_factory=list)
    unlocked: dict[str, dict[str, Any]] = field(default_factory=dict)

    def xp(self, amount: int, reason: str, label: str, at: datetime, ref: str | None = None) -> None:
        if amount:
            self.events.append({"amount": int(amount), "reason": reason, "label": label, "at": at, "ref": ref})

    def unlock(self, code: str, at: datetime, ref: str | None = None) -> None:
        if code in self.unlocked or code not in lore.ACHIEVEMENT_BY_CODE:
            return
        a = lore.ACHIEVEMENT_BY_CODE[code]
        self.unlocked[code] = {"at": at, "ref": ref}
        self.xp(a["xp"], "achievement", a["name"], at, code)


def _end_of(d: date) -> datetime:
    return datetime.combine(d, time(23, 59))


def compute_state(user: User, today: date | None = None) -> dict[str, Any]:
    today = today or user_today(user)
    runs: list[Run] = sorted(user.runs, key=lambda r: r.started_at)
    workouts: list[PlannedWorkout] = list(
        db.session.scalars(
            db.select(PlannedWorkout)
            .filter_by(user_id=user.id)
            .options(selectinload(PlannedWorkout.plan), selectinload(PlannedWorkout.run))
            .order_by(PlannedWorkout.date)
        )
    )
    acc = _Acc()

    # ---- per-run XP and run-based achievements
    total_m = 0.0
    run_count = 0
    prev_date: date | None = None
    boss_count = 0
    km_thresholds = [(100, "parsecs_100"), (250, "parsecs_250"), (500, "parsecs_500"), (1000, "parsecs_1000")]
    dist_badges = [(4.95, "holo_5k"), (9.9, "holo_10k"), (21.0, "half_galaxy"), (29.8, "wall_30k"), (42.0, "legend")]
    for r in runs:
        km = r.distance_m / 1000.0
        w = r.workout
        cap_km = w.target_distance_km * 1.25 if (w and w.target_distance_km) else 20.0
        acc.xp(round(min(km, cap_km) * lore.XP_PER_KM), "run", f"{km:.1f} km run", r.started_at, r.id)
        total_m += r.distance_m
        run_count += 1
        local = local_datetime(user, r.started_at)

        acc.unlock("first_steps", r.started_at, r.id)
        if r.source == "gps":
            acc.unlock("holo_cartographer", r.started_at, r.id)
        if local.hour < 7:
            acc.unlock("dawn_patrol", r.started_at, r.id)
        if local.hour >= 20:
            acc.unlock("night_shift", r.started_at, r.id)
        walk_breaks = bool(
            w and w.structure and any(s.get("kind") == "walk" for s in (w.structure.get("segments") or []))
        )
        if r.duration_sec >= 1800 and not walk_breaks:
            acc.unlock("hyperspace_jump", r.started_at, r.id)
        if prev_date is not None and (r.local_date - prev_date).days >= 10:
            acc.unlock("comeback", r.started_at, r.id)
        prev_date = r.local_date
        for threshold, code in dist_badges:
            if km >= threshold:
                acc.unlock(code, r.started_at, r.id)
        for threshold, code in km_thresholds:
            if total_m / 1000.0 >= threshold:
                acc.unlock(code, r.started_at, r.id)
        if run_count >= 25:
            acc.unlock("consistency_25", r.started_at, r.id)
        if run_count >= 100:
            acc.unlock("consistency_100", r.started_at, r.id)
        if r.source in ("gps", "gpx") and is_negative_split(r.splits, r.distance_m):
            acc.unlock("negative_split", r.started_at, r.id)
        if w and w.kind == "long" and completion_ratio(w, r) >= COMPLETE_AT:
            boss_count += 1
            if boss_count >= 5:
                acc.unlock("boss_5", r.started_at, r.id)
            if boss_count >= 15:
                acc.unlock("boss_15", r.started_at, r.id)

    # ---- mission XP
    strength_done = 0
    mission_scores: dict[str, float] = {}
    mission_at: dict[str, datetime] = {}
    for w in workouts:
        if w.kind == "strength":
            if w.status == "done":
                strength_done += 1
                at = _end_of(w.date)
                acc.xp(lore.MISSION_XP["strength"], "mission", w.title, at, w.id)
                if strength_done >= 10:
                    acc.unlock("droid_maintenance", at, w.id)
            continue
        r = w.run
        if r is None:
            mission_scores[w.id] = 0.0
            continue
        status = completion_status(completion_ratio(w, r))
        base = lore.MISSION_XP.get(w.kind, 50)
        if status == "completed":
            mission_scores[w.id] = 1.0
            acc.xp(base, "mission", f"Mission complete: {w.title}", r.started_at, w.id)
        elif status == "partial":
            mission_scores[w.id] = 0.5
            acc.xp(round(base * 0.4), "mission", f"Partial mission: {w.title}", r.started_at, w.id)
        else:
            mission_scores[w.id] = 0.0
        mission_at[w.id] = r.started_at

    # ---- recovery check-ins
    for i, c in enumerate(sorted(user.checkins, key=lambda c: c.date), start=1):
        at = datetime.combine(c.date, time(12, 0))
        acc.xp(lore.CHECKIN_XP, "checkin", "Med-bay scan", at, c.id)
        if i >= 7:
            acc.unlock("medbay_7", at)
        if i >= 30:
            acc.unlock("medbay_30", at)

    # ---- weight-loss journey habits: weigh-ins, guided sessions, fuelled boss fights
    per_week: dict[date, int] = defaultdict(int)
    first_of_week: dict[date, date] = {}
    entries = sorted(user.body_entries, key=lambda e: e.date)
    for e in entries:
        monday = monday_of(e.date)
        first_of_week.setdefault(monday, e.date)
        if per_week[monday] < lore.WEIGH_IN_XP_PER_WEEK:
            per_week[monday] += 1
            acc.xp(lore.WEIGH_IN_XP, "weigh_in", "Weigh-in logged", datetime.combine(e.date, time(8, 0)), e.id)
    streak_weeks = 0
    prev_monday: date | None = None
    for monday in sorted(first_of_week):
        streak_weeks = streak_weeks + 1 if prev_monday and (monday - prev_monday).days == 7 else 1
        prev_monday = monday
        if streak_weeks >= 4:
            acc.unlock("ledger_4", datetime.combine(first_of_week[monday], time(8, 0)))
            break
    _steady_descent(acc, entries)

    strength_sessions = mobility_sessions = 0
    xp_days: set[tuple[str, date]] = set()
    for s in sorted(user.training_sessions, key=lambda s: s.started_at):
        if s.kind == "strength":
            strength_sessions += 1
            if strength_sessions >= 12:
                acc.unlock("reinforced_hull", s.started_at, s.id)
        else:
            mobility_sessions += 1
            if mobility_sessions >= 10:
                acc.unlock("nimbara_calm", s.started_at, s.id)
        # Sessions done for a planned strength mission earn that mission's XP instead.
        if s.workout_id is None and (s.kind, s.local_date) not in xp_days:
            xp_days.add((s.kind, s.local_date))
            label = "Droid maintenance session" if s.kind == "strength" else "Mobility session"
            acc.xp(lore.SESSION_XP.get(s.kind, 10), "session", label, s.started_at, s.id)

    fuelled = 0
    for r in runs:
        w = r.workout
        if r.fueled and w and w.kind in ("long", "race") and completion_ratio(w, r) >= COMPLETE_AT:
            fuelled += 1
            if fuelled >= 3:
                acc.unlock("fuelled_boss_3", r.started_at, r.id)

    # ---- weeks, streaks
    by_week: dict[date, list[PlannedWorkout]] = defaultdict(list)
    for w in workouts:
        if w.kind in lore.RUN_KINDS:
            by_week[monday_of(w.date)].append(w)
    current_monday = monday_of(today)
    weeks_out: list[dict[str, Any]] = []
    streak = best_streak = 0
    for monday in sorted(by_week):
        items = by_week[monday]
        score = sum(mission_scores.get(w.id, 0.0) for w in items) / len(items)
        ended = monday < current_monday
        flawless = all(mission_scores.get(w.id, 0.0) == 1.0 for w in items)
        cleared = score >= 0.8
        evaluated = ended or (monday == current_monday and flawless)
        if monday > current_monday:
            break
        if evaluated:
            stamps = [mission_at[w.id] for w in items if w.id in mission_at]
            at = max(stamps) if stamps else _end_of(monday + timedelta(days=6))
            if cleared:
                streak += 1
                best_streak = max(best_streak, streak)
                mult = 1 + 0.1 * min(streak - 1, 5)
                bonus = lore.WEEK_FLAWLESS_XP if flawless else lore.WEEK_CLEARED_XP
                acc.xp(round(bonus * mult), "week", "Flawless sector" if flawless else "Sector cleared", at, monday.isoformat())
                acc.unlock("sector_cleared", at)
                if flawless:
                    acc.unlock("flawless_sector", at)
                if streak >= 4:
                    acc.unlock("hyperlane_4", at)
                if streak >= 12:
                    acc.unlock("hyperlane_12", at)
            elif ended:
                streak = 0
        weeks_out.append(
            {"start": monday.isoformat(), "score": round(score, 3), "cleared": cleared and evaluated,
             "flawless": flawless and evaluated, "evaluated": evaluated, "missions": len(items)}
        )

    # ---- planets (phases)
    active_plan_workouts = [w for w in workouts if w.plan.active]
    planets_out = []
    for planet in lore.PLANETS:
        items = [w for w in active_plan_workouts if w.phase == planet["phase"] and w.kind in lore.RUN_KINDS]
        total = len(items)
        done = sum(mission_scores.get(w.id, 0.0) for w in items)
        progress = done / total if total else 0.0
        if total:
            first, last = items[0].date, items[-1].date
            if progress >= 0.75 and planet["phase"] != "race":
                # Unlocked when the running completion crossed 75%.
                running = 0.0
                crossed_at = None
                for w in sorted(items, key=lambda x: mission_at.get(x.id, datetime.max)):
                    running += mission_scores.get(w.id, 0.0)
                    if running / total >= 0.75 and w.id in mission_at:
                        crossed_at = mission_at[w.id]
                        break
                acc.unlock(f"liberated_{planet['code']}", crossed_at or _end_of(last))
            if today > last:
                status = "liberated" if progress >= 0.75 else "visited"
            elif today >= first:
                status = "active"
            else:
                status = "locked"
        else:
            first = last = None
            status = "bypassed"
        planets_out.append(
            {**{k: planet[k] for k in ("code", "name", "phase", "biome", "color", "boss", "lore")},
             "missions": total, "progress": round(progress, 3), "status": status,
             "start": first.isoformat() if first else None, "end": last.isoformat() if last else None}
        )

    # Before the first mission, the first world on the route is where you're headed.
    if not any(p["status"] == "active" for p in planets_out):
        upcoming = next((p for p in planets_out if p["status"] == "locked"), None)
        if upcoming is not None and not any(p["status"] in ("liberated", "visited") for p in planets_out[planets_out.index(upcoming) + 1:]):
            upcoming["status"] = "active"

    # ---- totals
    xp_total = sum(e["amount"] for e in acc.events)
    idx, rank_name, nxt, nxt_name, cur_thr = lore.rank_for_xp(xp_total)
    legend = "legend" in acc.unlocked
    progress = 1.0 if nxt is None else (xp_total - cur_thr) / (nxt - cur_thr)

    # ---- reactor heat (acute:chronic workload)
    acute = sum(r.distance_m for r in runs if 0 <= (today - r.local_date).days < 7) / 1000
    chronic = sum(r.distance_m for r in runs if 0 <= (today - r.local_date).days < 28) / 1000 / 4
    ratio = acute / chronic if chronic > 0 else (2.0 if acute > 0 else 0.0)
    if acute < 8 or chronic < 3:
        heat = "cool" if acute < 8 else "warm"
    elif ratio > 1.5:
        heat = "hot"
    elif ratio > 1.3:
        heat = "warm"
    elif ratio < 0.7:
        heat = "cooling"
    else:
        heat = "optimal"

    achievements = []
    for a in lore.ACHIEVEMENTS:
        u = acc.unlocked.get(a["code"])
        achievements.append({**a, "unlocked_at": iso(u["at"]) if u else None})

    events_sorted = sorted(acc.events, key=lambda e: e["at"], reverse=True)
    return {
        "xp": xp_total,
        "rank": {
            "index": idx, "name": lore.LEGEND_RANK if legend else rank_name, "base_name": rank_name,
            "threshold": cur_thr, "next_threshold": nxt, "next_name": nxt_name, "progress": round(progress, 4),
        },
        "legend": legend,
        "streak": {"current": streak, "best": best_streak},
        "weeks": weeks_out[-26:],
        "planets": planets_out,
        "achievements": achievements,
        "unlocked_codes": sorted(acc.unlocked),
        "totals": {
            "km": round(total_m / 1000, 2),
            "runs": run_count,
            "seconds": sum(r.duration_sec for r in runs),
            "longest_km": round(max((r.distance_m for r in runs), default=0) / 1000, 2),
        },
        "heat": {"level": heat, "acute_km": round(acute, 1), "chronic_km": round(chronic, 1), "ratio": round(ratio, 2)},
        "recent_xp": [{**e, "at": iso(e["at"])} for e in events_sorted[:12]],
        "ranks": [{"threshold": t, "name": n} for t, n in lore.RANKS],
    }


def _steady_descent(acc: _Acc, entries: list[Any]) -> None:
    """Four consecutive weeks where the week-end trend fell, but by no more than 1% of body weight."""
    from .body import trend_points

    points = trend_points(entries)
    if len(points) < 5:
        return
    week_end: dict[date, Any] = {}
    for p in points:
        week_end[monday_of(p.date)] = p  # last point of each week wins
    mondays = sorted(week_end)
    run = 0
    for prev, cur in zip(mondays, mondays[1:], strict=False):
        a, b = week_end[prev], week_end[cur]
        loss = a.trend - b.trend
        safe = (cur - prev).days == 7 and 0.05 <= loss <= 0.01 * a.trend
        run = run + 1 if safe else 0
        if run >= 4:
            acc.unlock("steady_descent", datetime.combine(b.date, time(8, 0)))
            return


def diff_states(before: dict[str, Any], after: dict[str, Any]) -> dict[str, Any]:
    from .hangar import CREDIT_RATE

    new_codes = set(after["unlocked_codes"]) - set(before["unlocked_codes"])
    unlocked = [a for a in after["achievements"] if a["code"] in new_codes]
    return {
        "xp_gained": after["xp"] - before["xp"],
        "credits_gained": after["xp"] // CREDIT_RATE - before["xp"] // CREDIT_RATE,
        "xp_total": after["xp"],
        "rank_up": after["rank"]["index"] > before["rank"]["index"] or (after["legend"] and not before["legend"]),
        "rank": after["rank"],
        "unlocked": unlocked,
        "streak": after["streak"],
    }
