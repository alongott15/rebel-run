"""Weight-loss journey: weigh-in trend, goal guardrails and warnings.

Principles (a marathon build and a calorie deficit pull against each other):
* Day-to-day scale readings swing with water and glycogen, so everything is based on a
  smoothed trend (exponentially weighted moving average), never on a single weigh-in.
* Goals are paced safely: at most 0.75 kg or 1% of body weight a week, and never below a
  healthy weight for the pilot's height (BMI 18.5).
* Losing faster than 1% a week for three weeks is a warning sign, and the fuel plan then
  pauses the deficit.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any

from ..models import BodyEntry, Profile

SMOOTHING = 0.1          # weight of a new reading in the daily trend
MIN_RATE = 0.1           # kg / week
MAX_RATE_ABS = 0.75      # kg / week
MAX_RATE_FRACTION = 0.01  # of body weight per week
HEALTHY_BMI = 18.5
FAST_LOSS_FRACTION = 0.01  # per week, sustained over the regression window
DEFAULT_RATE = 0.4


@dataclass(frozen=True)
class TrendPoint:
    date: date
    weight: float
    trend: float


def trend_points(entries: list[BodyEntry]) -> list[TrendPoint]:
    """Exponentially smoothed trend. Gaps between weigh-ins count as more days of smoothing."""
    out: list[TrendPoint] = []
    prev_trend: float | None = None
    prev_date: date | None = None
    for e in sorted(entries, key=lambda x: x.date):
        if prev_trend is None or prev_date is None:
            t = e.weight_kg
        else:
            days = max(1, (e.date - prev_date).days)
            alpha = 1 - (1 - SMOOTHING) ** days
            t = prev_trend + alpha * (e.weight_kg - prev_trend)
        out.append(TrendPoint(e.date, round(e.weight_kg, 2), round(t, 2)))
        prev_trend, prev_date = t, e.date
    return out


def weekly_rate(points: list[TrendPoint], today: date, window_days: int = 21) -> float | None:
    """Least-squares slope of the weigh-ins over the last three weeks, in kg/week (negative = losing).

    Fitting a line through the raw readings averages out the daily noise without the lag
    that the smoothed trend has, so the measured pace isn't understated."""
    recent = [p for p in points if 0 <= (today - p.date).days <= window_days]
    if len(recent) < 3 or (recent[-1].date - recent[0].date).days < 7:
        return None
    xs = [(p.date - recent[0].date).days for p in recent]
    ys = [p.weight for p in recent]
    n = len(xs)
    mx, my = sum(xs) / n, sum(ys) / n
    sxx = sum((x - mx) ** 2 for x in xs)
    if sxx == 0:
        return None
    slope = sum((x - mx) * (y - my) for x, y in zip(xs, ys, strict=True)) / sxx
    return round(slope * 7, 2)


def bmi(weight_kg: float, height_cm: float | None) -> float | None:
    if not height_cm:
        return None
    m = height_cm / 100
    return round(weight_kg / (m * m), 1)


def healthy_min_weight(height_cm: float | None) -> float | None:
    if not height_cm:
        return None
    m = height_cm / 100
    return math.ceil(HEALTHY_BMI * m * m * 10) / 10


def max_rate(weight_kg: float) -> float:
    return round(min(MAX_RATE_ABS, MAX_RATE_FRACTION * weight_kg), 2)


def goal_problems(goal_kg: float, rate: float, current_kg: float | None, height_cm: float | None) -> dict[str, str]:
    """Field errors for an unsafe goal (empty dict = fine)."""
    problems: dict[str, str] = {}
    floor = healthy_min_weight(height_cm)
    if floor is not None and goal_kg < floor:
        problems["goal_weight_kg"] = (
            f"That's below a healthy weight for your height. The lowest goal Rebel Run sets is {floor:.1f} kg."
        )
    if current_kg is not None and goal_kg >= current_kg:
        problems["goal_weight_kg"] = "Set a goal below your current trend weight."
    cap = max_rate(current_kg) if current_kg else MAX_RATE_ABS
    if rate < MIN_RATE or rate > cap + 1e-9:
        problems["goal_rate_kg_week"] = f"Choose a pace between {MIN_RATE} and {cap} kg a week."
    return problems


def fast_loss(rate: float | None, trend_kg: float | None) -> bool:
    return rate is not None and trend_kg is not None and -rate > FAST_LOSS_FRACTION * trend_kg


def weigh_in_weeks(entries: list[BodyEntry]) -> list[date]:
    """Mondays of weeks with at least one weigh-in, ascending."""
    return sorted({e.date - timedelta(days=e.date.weekday()) for e in entries})


def summary(profile: Profile, entries: list[BodyEntry], today: date) -> dict[str, Any]:
    points = trend_points(entries)
    latest = points[-1] if points else None
    rate = weekly_rate(points, today)
    trend_kg = latest.trend if latest else None
    goal: dict[str, Any] | None = None
    warnings: list[str] = []
    if profile.goal_weight_kg and trend_kg is not None:
        to_go = round(trend_kg - profile.goal_weight_kg, 1)
        planned = profile.goal_rate_kg_week or DEFAULT_RATE
        # Fuel days (long runs, peak and taper) carry no deficit, so real progress is slower than the
        # planned pace; prefer the observed rate once there is one.
        pace = -rate if rate is not None and rate < -0.05 else planned * 0.7
        projected = today + timedelta(weeks=to_go / pace) if to_go > 0 and pace > 0 else None
        goal = {
            "weight_kg": profile.goal_weight_kg,
            "rate_kg_week": planned,
            "to_go_kg": max(0.0, to_go),
            "reached": to_go <= 0,
            "projected_date": projected.isoformat() if projected else None,
            "set_on": profile.goal_set_on.isoformat() if profile.goal_set_on else None,
        }
        if to_go <= 0:
            warnings.append("Goal reached. The fuel plan switches to maintenance: well done, courier.")
    if fast_loss(rate, trend_kg):
        warnings.append(
            "You're losing more than 1% of your weight a week. The fuel plan pauses the deficit until it settles, "
            "because under-fuelling a marathon build raises injury risk."
        )
    stale = latest is not None and (today - latest.date).days > 14
    return {
        "latest": {"date": latest.date.isoformat(), "weight_kg": latest.weight} if latest else None,
        "trend_kg": trend_kg,
        "weekly_rate_kg": rate,
        "bmi": bmi(trend_kg, profile.height_cm) if trend_kg is not None else None,
        "healthy_min_kg": healthy_min_weight(profile.height_cm),
        "max_rate_kg_week": max_rate(trend_kg) if trend_kg else MAX_RATE_ABS,
        "goal": goal,
        "warnings": warnings,
        "stale": stale,
        "points": [
            {"date": p.date.isoformat(), "weight_kg": p.weight, "trend_kg": p.trend}
            for p in points if (today - p.date).days <= 180
        ],
    }
