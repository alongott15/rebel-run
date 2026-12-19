"""Daily steps: a goal that starts just above what the pilot already walks and moves by 500 a week."""

from __future__ import annotations

from datetime import date, timedelta
from typing import Any

from ..models import StepDay, User
from . import forge
from .plan_generator import monday_of


def _rows(user: User) -> list[StepDay]:
    return sorted(user.step_days, key=lambda r: r.date)


def refresh_goal(user: User, today: date) -> str | None:
    """Set the first goal once there is data, then review it weekly. Returns what changed."""
    p = user.profile
    rows = _rows(user)
    if not p.steps_goal_auto:
        return None
    if p.steps_goal is None:
        if not rows:
            return None
        recent = [r.steps for r in rows if today - timedelta(days=14) <= r.date < today]
        p.steps_goal = forge.initial_step_goal(recent)
        p.steps_goal_set_on = today
        p.steps_goal_started = p.steps_goal_started or today
        return "set"
    since = p.steps_goal_set_on or today
    if (today - since).days < 7:
        return None
    week = [r.steps for r in rows if max(since, today - timedelta(days=7)) <= r.date < today]
    new, why = forge.review_step_goal(p.steps_goal, week)
    p.steps_goal = new
    p.steps_goal_set_on = today
    return why


def goal_for(user: User, day: date, existing: int | None) -> int | None:
    """The goal a day counts against: frozen once written, except today's, which follows the current goal."""
    p = user.profile
    if p.steps_goal is None or p.steps_goal_started is None or day < p.steps_goal_started:
        return existing
    return existing if existing is not None and day < (p.steps_goal_set_on or day) else p.steps_goal


def day_dict(r: StepDay) -> dict[str, Any]:
    return {
        "date": r.date.isoformat(),
        "steps": r.steps,
        "goal": r.goal,
        "hit": bool(r.goal and r.steps >= r.goal),
        "source": r.source,
    }


def streaks(rows: list[StepDay], today: date) -> tuple[int, int]:
    """(current, best) runs of consecutive days on goal. Today not yet hit doesn't break the run."""
    best = run = 0
    prev: date | None = None
    hits = [r.date for r in rows if r.goal and r.steps >= r.goal]
    for d in hits:
        run = run + 1 if prev and (d - prev).days == 1 else 1
        best = max(best, run)
        prev = d
    current = run if prev and (today - prev).days <= 1 else 0
    return current, best


def steps_state(user: User, today: date) -> dict[str, Any]:
    p = user.profile
    rows = _rows(user)
    by_date = {r.date: r for r in rows}
    week_start = monday_of(today)
    week_rows = [r for r in rows if week_start <= r.date <= today]
    last7 = [r.steps for r in rows if today - timedelta(days=7) <= r.date < today]
    current, best = streaks(rows, today)
    t = by_date.get(today)
    return {
        "goal": p.steps_goal,
        "auto": bool(p.steps_goal_auto),
        "next_review": (p.steps_goal_set_on + timedelta(days=7)).isoformat()
        if (p.steps_goal_auto and p.steps_goal_set_on) else None,
        "limits": {"min": forge.STEPS_MIN_GOAL, "max": forge.STEPS_MAX_GOAL},
        "today": {
            "date": today.isoformat(),
            "steps": t.steps if t else None,
            "goal": (t.goal if t and t.goal else p.steps_goal),
            "hit": bool(t and t.goal and t.steps >= t.goal),
            "source": t.source if t else None,
        },
        "days": [day_dict(r) for r in rows if r.date >= today - timedelta(days=34)],
        "week": {
            "start": week_start.isoformat(),
            "total": sum(r.steps for r in week_rows),
            "hits": sum(1 for r in week_rows if r.goal and r.steps >= r.goal),
            "days_logged": len(week_rows),
        },
        "average_7": round(sum(last7) / len(last7)) if last7 else None,
        "streak": {"current": current, "best": best},
        "total": sum(r.steps for r in rows),
    }


def apply_current_goal(user: User) -> None:
    """Days in the current review window count against the current goal."""
    p = user.profile
    if p.steps_goal is None or p.steps_goal_started is None:
        return
    since = max(p.steps_goal_started, p.steps_goal_set_on or p.steps_goal_started)
    for r in user.step_days:
        if r.date >= since:
            r.goal = p.steps_goal


def upsert(user: User, day: date, steps: int, source: str) -> StepDay:
    row = next((r for r in user.step_days if r.date == day), None)
    if row is None:
        row = StepDay(date=day, steps=steps, source=source)
        user.step_days.append(row)
    else:
        row.steps = steps
        row.source = source
    row.goal = goal_for(user, day, row.goal)
    return row
