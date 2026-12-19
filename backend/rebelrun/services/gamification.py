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


def compute_state(user: User, today: date | None = None, *, with_events: bool = False) -> dict[str, Any]:
    """Everything the game derives from the pilot's history. `with_events` adds every XP event (for reports)."""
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
    done_at: dict[str, datetime] = {}
    for s in user.training_sessions:
        if s.workout_id:
            done_at[s.workout_id] = min(done_at.get(s.workout_id, s.started_at), s.started_at)
    for t in user.trials:
        if t.workout_id:
            done_at[t.workout_id] = min(done_at.get(t.workout_id, t.started_at), t.started_at)
    for w in workouts:
        if w.kind in lore.NON_RUN_KINDS:
            done = w.status == "done"
            mission_scores[w.id] = 1.0 if done else 0.0
            if not done:
                continue
            at = done_at.get(w.id, _end_of(w.date))
            mission_at[w.id] = at
            if w.kind == "trial":
                continue  # trial XP comes from the trial itself
            strength_done += 1
            forge_mission = (w.structure or {}).get("type") == "forge"
            xp = lore.FORGE_SESSION_XP if forge_mission else lore.MISSION_XP["strength"]
            acc.xp(xp, "mission", w.title, at, w.id)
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

    strength_sessions = mobility_sessions = forge_sessions = 0
    xp_days: set[tuple[str, date]] = set()
    for s in sorted(user.training_sessions, key=lambda s: s.started_at):
        if s.kind == "strength":
            strength_sessions += 1
            if strength_sessions >= 12:
                acc.unlock("reinforced_hull", s.started_at, s.id)
            if s.routine.startswith("forge_"):
                forge_sessions += 1
                for n, code in ((1, "forge_first"), (25, "forge_25"), (75, "forge_75")):
                    if forge_sessions >= n:
                        acc.unlock(code, s.started_at, s.id)
        else:
            mobility_sessions += 1
            if mobility_sessions >= 10:
                acc.unlock("nimbara_calm", s.started_at, s.id)
        # Sessions done for a planned strength mission earn that mission's XP instead.
        if s.workout_id is None and (s.kind, s.local_date) not in xp_days:
            xp_days.add((s.kind, s.local_date))
            label = "Droid maintenance session" if s.kind == "strength" else "Mobility session"
            if s.routine.startswith("forge_"):
                label = "Forge session"
            acc.xp(lore.SESSION_XP.get(s.kind, 10), "session", label, s.started_at, s.id)

    _trials(acc, user)
    _steps(acc, user)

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
        # Weeks count runs plus Forge sessions and trials (classic strength add-ons stay optional).
        if w.kind in lore.RUN_KINDS or w.kind == "trial" or (w.structure or {}).get("type") == "forge":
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
    # Liberation counts on every plan that recorded its phase targets (so switching to the Forge or
    # starting a new plan never takes a liberated planet away); the map shows the active plan.
    by_plan: dict[str, list[PlannedWorkout]] = defaultdict(list)
    for w in workouts:
        if w.kind in lore.RUN_KINDS:
            by_plan[w.plan_id].append(w)
    for plan_items in by_plan.values():
        plan = plan_items[0].plan
        targets = (plan.summary or {}).get("phase_targets")
        if not plan.active and targets is None:
            continue
        for planet in lore.PLANETS[:-1]:
            items = [w for w in plan_items if w.phase == planet["phase"]]
            total = max(len(items), int((targets or {}).get(planet["phase"], 0)))
            if not items or not total:
                continue
            if sum(mission_scores.get(w.id, 0.0) for w in items) / total < 0.75:
                continue
            # Unlocked when the running completion crossed 75%.
            running = 0.0
            crossed_at = None
            for w in sorted(items, key=lambda x: mission_at.get(x.id, datetime.max)):
                running += mission_scores.get(w.id, 0.0)
                if running / total >= 0.75 and w.id in mission_at:
                    crossed_at = mission_at[w.id]
                    break
            acc.unlock(f"liberated_{planet['code']}", crossed_at or _end_of(items[-1].date))

    active_plan_workouts = [w for w in workouts if w.plan.active]
    active_targets = next(((w.plan.summary or {}).get("phase_targets") or {} for w in active_plan_workouts), {})
    planets_out = []
    for planet in lore.PLANETS:
        items = [w for w in active_plan_workouts if w.phase == planet["phase"] and w.kind in lore.RUN_KINDS]
        total = max(len(items), int(active_targets.get(planet["phase"], 0))) if items else 0
        done = sum(mission_scores.get(w.id, 0.0) for w in items)
        progress = done / total if total else 0.0
        if total:
            first, last = items[0].date, items[-1].date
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
    out = {
        "focus": user.profile.training_focus if user.profile else "marathon",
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
    if with_events:
        out["events"] = events_sorted
        out["unlocked_at"] = {code: u["at"] for code, u in acc.unlocked.items()}
    return out


def _trials(acc: _Acc, user: User) -> None:
    """Trial XP (at most one paid trial every three weeks) and trial badges."""
    last_paid: date | None = None
    for t in sorted(user.trials, key=lambda t: t.started_at):
        if last_paid is None or (t.date - last_paid).days >= 21:
            last_paid = t.date
            acc.xp(lore.MISSION_XP["trial"], "trial", "Fitness trial", t.started_at, t.id)
        acc.unlock("trial_first", t.started_at, t.id)
        before, after = t.levels_before or {}, t.levels_after or {}
        if not t.baseline and any(after.get(p, 0) > before.get(p, 99) for p in after):
            acc.unlock("trial_level_up", t.started_at, t.id)
        if after.get("push", 0) >= 4:
            acc.unlock("floor_pilot", t.started_at, t.id)


def _steps(acc: _Acc, user: User) -> None:
    """5 XP per day on goal (5 days a week at most), plus streak and volume badges."""
    rows = sorted(user.step_days, key=lambda r: r.date)
    paid: dict[date, int] = defaultdict(int)
    week_total: dict[date, int] = defaultdict(int)
    total = 0
    run = 0
    prev_hit: date | None = None
    for r in rows:
        at = datetime.combine(r.date, time(21, 0))
        monday = monday_of(r.date)
        week_total[monday] += r.steps
        total += r.steps
        if week_total[monday] >= 100_000:
            acc.unlock("steps_week_100k", at)
        if total >= 1_000_000:
            acc.unlock("steps_million", at)
        if r.goal and r.steps >= r.goal:
            if paid[monday] < lore.STEP_GOAL_XP_PER_WEEK:
                paid[monday] += 1
                acc.xp(lore.STEP_GOAL_XP, "steps", "Step goal reached", at, r.id)
            run = run + 1 if prev_hit and (r.date - prev_hit).days == 1 else 1
            prev_hit = r.date
            if run >= 7:
                acc.unlock("steps_streak_7", at)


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
