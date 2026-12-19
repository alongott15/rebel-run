"""Marathon plan generator.

Design principles (for a runner returning after years off):

* Start with run/walk intervals (Foundation) until 30 minutes of continuous
  running feels comfortable.
* Long run grows smoothly but never more than ~15% (max +3 km) per week.
* Every 4th week is a cutback week (~70% long run) so the body adapts.
* Mostly easy running; one quality session per week once the base exists.
* Peak long run (≈ 3 weeks before the race) is capped by time (~3h15) so a
  slower runner isn't out for 4+ hours.
* 3-week taper, race week ends with the marathon.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any

from .lore import PLANET_BY_PHASE, RUN_KINDS, STRENGTH_ROUTINE, briefing_for

MIN_WEEKS = 8
MAX_WEEKS = 52
MARATHON_KM = 42.195
CUTBACK_FACTOR = 0.7
LONG_RUN_TIME_CAP_SEC = 3 * 3600 + 15 * 60

# (run seconds, walk seconds, repetitions)
FOUNDATION_STEPS: list[tuple[int, int, int]] = [
    (60, 90, 8),
    (90, 90, 8),
    (120, 60, 8),
    (180, 60, 7),
    (240, 60, 6),
    (300, 60, 5),
    (480, 60, 4),
    (600, 60, 3),
    (900, 60, 2),
    (1800, 0, 1),
]

ABILITIES: dict[str, dict[str, Any]] = {
    "couch": {
        "label": "Starting from zero",
        "foundation": FOUNDATION_STEPS,
        "lr_start": 6.0,
        "lr_peak": 28.0,
        "recommended_weeks": 34,
        "max_foundation_days": 3,
    },
    "returning": {
        "label": "Returning runner",
        "foundation": FOUNDATION_STEPS[4:],
        "lr_start": 6.0,
        "lr_peak": 30.0,
        "recommended_weeks": 26,
        "max_foundation_days": 4,
    },
    "base": {
        "label": "Running a little",
        "foundation": [],
        "lr_start": 9.0,
        "lr_peak": 32.0,
        "recommended_weeks": 18,
        "max_foundation_days": 6,
    },
    "trained": {
        "label": "Running regularly",
        "foundation": [],
        "lr_start": 14.0,
        "lr_peak": 32.0,
        "recommended_weeks": 14,
        "max_foundation_days": 6,
    },
}

# Run-day offsets relative to the long-run day, and which offset hosts the quality session.
DAY_PATTERNS: dict[int, tuple[list[int], int]] = {
    3: ([-5, -3, 0], -3),
    4: ([-5, -3, -2, 0], -3),
    5: ([-5, -4, -2, -1, 0], -4),
    6: ([-5, -4, -3, -2, -1, 0], -4),
}

EST_RUN_PACE = 450  # sec/km used to estimate run/walk distances
EST_WALK_PACE = 600


class PlanError(ValueError):
    pass


@dataclass
class PlanParams:
    start_date: date
    race_date: date
    ability: str = "returning"
    days_per_week: int = 4
    long_run_day: int = 5
    recent_5k_sec: int | None = None
    goal_time_sec: int | None = None
    strength: bool = True


# --------------------------------------------------------------------------- helpers


def monday_of(d: date) -> date:
    return d - timedelta(days=d.weekday())


def r05(x: float) -> float:
    """Round to the nearest 0.5 km."""
    return round(x * 2) / 2


def compute_paces(recent_5k_sec: int | None) -> dict[str, Any] | None:
    """Training paces (sec/km) from a recent 5K, plus a marathon projection (Riegel)."""
    if not recent_5k_sec:
        return None
    p5 = recent_5k_sec / 5.0
    marathon_sec = recent_5k_sec * (MARATHON_KM / 5.0) ** 1.06
    mp = marathon_sec / MARATHON_KM
    return {
        "easy": [round(p5 * 1.22), round(p5 * 1.36)],
        "long": [round(p5 * 1.25), round(p5 * 1.38)],
        "marathon": round(mp),
        "tempo": [round(p5 * 1.05), round(p5 * 1.09)],
        "interval": [round(p5 * 0.98), round(p5 * 1.02)],
        "projected_marathon_sec": round(marathon_sec),
    }


def _runwalk_duration(step: tuple[int, int, int], reps: int | None = None) -> int:
    run, walk, n = step
    n = reps or n
    return 300 + n * run + max(0, n - 1) * walk + 300


def _runwalk_est_km(step: tuple[int, int, int], reps: int | None = None) -> float:
    run, walk, n = step
    n = reps or n
    walk_total = 600 + max(0, n - 1) * walk
    return round(n * run / EST_RUN_PACE + walk_total / EST_WALK_PACE, 1)


def _simulate_long_runs(start: float, g: float, steps: int) -> list[float]:
    vals = [start]
    for _ in range(steps - 1):
        cur = vals[-1]
        cap = min(max(0.15 * cur, 1.0), 3.0)
        vals.append(min(cur * g, cur + cap))
    return vals


def long_run_progression(start: float, peak: float, steps: int) -> list[float]:
    """Smooth (geometric) growth from start to peak over ``steps`` values, respecting
    the weekly increase cap. If the cap makes the peak unreachable, the curve tops out lower."""
    if steps <= 1:
        return [min(start, peak)]
    if start >= peak:
        return [peak] * steps
    lo, hi = 1.0, 1.3
    if _simulate_long_runs(start, hi, steps)[-1] < peak:
        return _simulate_long_runs(start, hi, steps)
    for _ in range(40):
        mid = (lo + hi) / 2
        if _simulate_long_runs(start, mid, steps)[-1] >= peak:
            hi = mid
        else:
            lo = mid
    vals = _simulate_long_runs(start, hi, steps)
    vals[-1] = min(vals[-1], peak)
    return vals


# --------------------------------------------------------------------------- workouts


def _wk(
    *,
    day: date,
    week: int,
    phase: str,
    kind: str,
    title: str,
    instructions: str,
    intensity: str = "easy",
    km: float | None = None,
    sec: int | None = None,
    structure: dict[str, Any] | None = None,
) -> dict[str, Any]:
    return {
        "date": day,
        "week_index": week,
        "phase": phase,
        "kind": kind,
        "title": title,
        "briefing": briefing_for(kind, f"{day.isoformat()}-{kind}"),
        "instructions": instructions,
        "intensity": intensity,
        "target_distance_km": km,
        "target_duration_sec": sec,
        "structure": structure,
    }


def _runwalk_workout(day, week, step, long=False, boss=""):
    run, walk, reps = step
    if long:
        reps = reps + 1 if walk else reps
        run_sec = run if walk else run + 600
    else:
        run_sec = run
    step2 = (run_sec, walk, reps)
    dur = _runwalk_duration(step2)
    if walk:
        main = f"{reps} × ({_fmt_dur(run_sec)} run / {_fmt_dur(walk)} walk)"
    else:
        main = f"{_fmt_dur(run_sec)} continuous easy running"
    instr = f"5 min brisk walk warm-up · {main} · 5 min walk cool-down. Run at an easy, conversational effort (RPE 3–4/10)."
    structure = {
        "type": "intervals",
        "zone": "easy",
        "warmup_sec": 300,
        "cooldown_sec": 300,
        "reps": reps,
        "segments": [{"kind": "run", "sec": run_sec}] + ([{"kind": "walk", "sec": walk}] if walk else []),
    }
    title = f"Boss: {boss}" if long else ("Dune Crossing" if walk else "Steady Flight")
    return _wk(
        day=day, week=week, phase="foundation", kind="long" if long else "runwalk", title=title,
        instructions=instr, sec=dur, km=_runwalk_est_km(step2), structure=structure,
    )


def _fmt_dur(sec: int) -> str:
    if sec % 60 == 0:
        return f"{sec // 60} min"
    if sec < 60:
        return f"{sec} s"
    return f"{sec // 60}:{sec % 60:02d} min"


def _easy(day, week, phase, km, title="Patrol Run"):
    return _wk(
        day=day, week=week, phase=phase, kind="easy", title=title, km=r05(km),
        instructions=f"{r05(km):g} km easy. Conversational effort (RPE 3–4/10) — you should be able to talk in full sentences.",
        structure={"zone": "easy"},
    )


def _strides(day, week, phase, km):
    km = r05(km)
    return _wk(
        day=day, week=week, phase=phase, kind="strides", title="Patrol + Thruster Bursts", km=km,
        instructions=f"{km:g} km easy, then 6 × 20 s strides: smooth, fast and relaxed with a full walk-back recovery.",
        structure={"zone": "easy"},
    )


def _quality(day, week, phase, km, kind, ability):
    km = r05(max(km, 4.0))
    if kind == "tempo":
        tempo_km = max(2.0, min(10.0, r05(km * 0.45)))
        wu = r05(max(1.5, (km - tempo_km) * 0.55))
        cd = max(1.0, r05(km - tempo_km - wu))
        return _wk(
            day=day, week=week, phase=phase, kind="tempo", title="Hyperlane Run", intensity="hard", km=r05(wu + tempo_km + cd),
            instructions=(
                f"{wu:g} km easy warm-up · {tempo_km:g} km comfortably hard (RPE 6–7/10, short phrases only) · "
                f"{cd:g} km easy cool-down."
            ),
            structure={"type": "tempo", "zone": "tempo", "warmup_km": wu, "main_km": tempo_km, "cooldown_km": cd},
        )
    if kind == "intervals":
        reps = max(4, min(6, round(km / 2.2)))
        return _wk(
            day=day, week=week, phase=phase, kind="intervals", title="Starfighter Drills", intensity="hard", km=km,
            instructions=(
                f"15 min easy warm-up · {reps} × (4 min hard at 5–10K effort, RPE 7–8/10 / 2 min easy jog) · "
                "10 min easy cool-down."
            ),
            structure={
                "type": "intervals", "zone": "interval", "warmup_sec": 900, "cooldown_sec": 600, "reps": reps,
                "segments": [{"kind": "fast", "sec": 240}, {"kind": "jog", "sec": 120}],
            },
        )
    if kind == "fartlek":
        reps = max(6, min(10, round(km * 0.9)))
        return _wk(
            day=day, week=week, phase=phase, kind="fartlek", title="Evasive Manoeuvres", intensity="moderate", km=km,
            instructions=(
                f"10 min easy · {reps} × (1 min surge at RPE 7/10 / 2 min easy) · easy running to finish {km:g} km."
            ),
            structure={
                "type": "intervals", "zone": "easy", "warmup_sec": 600, "cooldown_sec": 600, "reps": reps,
                "segments": [{"kind": "fast", "sec": 60}, {"kind": "easy", "sec": 120}],
            },
        )
    # hills
    reps = max(6, min(10, round(km * 0.9)))
    return _wk(
        day=day, week=week, phase=phase, kind="hills", title="Ridge Assault", intensity="moderate", km=km,
        instructions=(
            f"15 min easy warm-up · {reps} × 60 s uphill at strong effort (RPE 7/10), jog back down · "
            f"easy running to finish {km:g} km."
        ),
        structure={
            "type": "intervals", "zone": "easy", "warmup_sec": 900, "cooldown_sec": 600, "reps": reps,
            "segments": [{"kind": "hill", "sec": 60}, {"kind": "jog", "sec": 90}],
        },
    )


def _long(day, week, phase, km, boss, mp_km=0.0):
    km = r05(km)
    if mp_km >= 2:
        instr = (
            f"{km:g} km. Run the first {km - mp_km:g} km easy, then the final {mp_km:g} km at goal marathon effort "
            "(RPE 5–6/10). Take fuel every 40–45 min and practise race-day nutrition."
        )
        structure = {"zone": "long", "mp_km": mp_km}
    else:
        fuel = " Take water and fuel every 40–45 min." if km >= 14 else ""
        instr = f"{km:g} km at an easy, patient effort (RPE 4–5/10). Finish feeling like you could go a bit further.{fuel}"
        structure = {"zone": "long"}
    return _wk(day=day, week=week, phase=phase, kind="long", title=f"Boss: {boss}", intensity="long", km=km,
               instructions=instr, structure=structure)


def _strength(day, week, phase):
    return _wk(day=day, week=week, phase=phase, kind="strength", title="Droid Maintenance", intensity="strength",
               sec=1200, instructions=STRENGTH_ROUTINE, structure=None)


# --------------------------------------------------------------------------- generator


def generate_plan(params: PlanParams) -> dict[str, Any]:
    if params.ability not in ABILITIES:
        raise PlanError("Unknown ability level.")
    if params.days_per_week not in DAY_PATTERNS:
        raise PlanError("Choose between 3 and 6 running days per week.")
    if not 0 <= params.long_run_day <= 6:
        raise PlanError("Invalid long-run day.")

    week1 = monday_of(params.start_date)
    calibration_day: date | None = None
    if params.start_date.weekday() >= 3:
        # Starting late in the week: begin properly next Monday, with one gentle
        # calibration session beforehand.
        week1 += timedelta(days=7)
        candidate = params.start_date + timedelta(days=1)
        if candidate < week1:
            calibration_day = candidate
    race_monday = monday_of(params.race_date)
    total_weeks = (race_monday - week1).days // 7 + 1
    if params.race_date <= params.start_date or total_weeks < MIN_WEEKS:
        raise PlanError(f"Your race needs to be at least {MIN_WEEKS} weeks away to train safely for a marathon.")
    if total_weeks > MAX_WEEKS:
        raise PlanError(f"Pick a race within {MAX_WEEKS} weeks — we'll plan the next one after you conquer this one.")

    ab = ABILITIES[params.ability]
    paces = compute_paces(params.recent_5k_sec)
    warnings: list[str] = []

    lr_peak = ab["lr_peak"]
    if paces:
        lr_peak = 32.0
        easy_pace = sum(paces["long"]) / 2
        time_capped = LONG_RUN_TIME_CAP_SEC / easy_pace
        lr_peak = min(lr_peak, max(26.0, r05(time_capped)))

    taper_weeks = 3 if total_weeks >= 16 else 2 if total_weeks >= 10 else 1
    foundation_steps = list(ab["foundation"])
    recommended = ab["recommended_weeks"]
    if foundation_steps and total_weeks < recommended:
        # Compress foundation proportionally, always ending with continuous running.
        keep = max(3, round(len(foundation_steps) * total_weeks / recommended))
        if keep < len(foundation_steps):
            idx = [round(i * (len(foundation_steps) - 1) / (keep - 1)) for i in range(keep)]
            foundation_steps = [foundation_steps[i] for i in sorted(set(idx))]
    foundation_weeks = len(foundation_steps)
    progressive_weeks = total_weeks - foundation_weeks - taper_weeks
    if progressive_weeks < 2:
        foundation_steps = foundation_steps[-max(0, total_weeks - taper_weeks - 2):] if foundation_steps else []
        foundation_weeks = len(foundation_steps)
        progressive_weeks = total_weeks - foundation_weeks - taper_weeks

    # Cutback pattern & long-run curve over progressive weeks.
    cutback = [((j + 1) % 4 == 0) and (j != progressive_weeks - 1) for j in range(progressive_weeks)]
    n_steps = cutback.count(False)
    lr_start = ab["lr_start"]
    if foundation_steps:
        last = foundation_steps[-1]
        long_last = (last[0], last[1], last[2] + 1) if last[1] else (last[0] + 600, 0, 1)
        lr_start = max(lr_start, r05(_runwalk_est_km(long_last)))
    curve = long_run_progression(lr_start, lr_peak, n_steps)
    peak_lr = r05(curve[-1])

    if total_weeks < recommended:
        warnings.append(
            f"Your timeline ({total_weeks} weeks) is shorter than the {recommended} weeks we recommend for a "
            f"{ab['label'].lower()}. The plan is compressed — listen to your body and consider a later race."
        )
    if peak_lr < lr_peak - 0.5:
        warnings.append(
            f"With this timeline your longest training run reaches {peak_lr:g} km (ideal: {lr_peak:g} km). "
            "You can still finish, but expect the final kilometres to be tough."
        )
    if peak_lr < 21:
        warnings.append("Consider a half marathon first — your body needs more time to safely build to 42 km.")

    # Phase layout within progressive weeks.
    if progressive_weeks >= 6:
        n_base = math.ceil(progressive_weeks * 0.35)
        n_peak = max(2, round(progressive_weeks * 0.25))
        n_build = progressive_weeks - n_base - n_peak
    else:
        n_base, n_build, n_peak = 0, progressive_weeks, 0
    prog_phase = ["base"] * n_base + ["build"] * n_build + ["peak"] * n_peak

    offsets, quality_offset = DAY_PATTERNS[params.days_per_week]
    workouts: list[dict[str, Any]] = []
    weekly: list[dict[str, Any]] = []
    d = params.long_run_day

    def day_for(monday: date, off: int) -> date:
        return monday + timedelta(days=(d + off) % 7)

    def strength_days(monday: date, run_offsets: list[int], count: int) -> list[date]:
        rest = [o for o in range(-6, 1) if o not in run_offsets and o not in (-6, -1)]
        # Spread: prefer offsets in the middle of the week.
        rest.sort(key=lambda o: abs(o + 3))
        return [day_for(monday, o) for o in rest[:count]]

    n_strength = 0
    if params.strength:
        n_strength = 2 if params.days_per_week <= 3 else 1 if params.days_per_week <= 5 else 0

    week_num = 0
    last_full_lr = lr_start
    step_i = 0

    # Foundation weeks
    for _fi, step in enumerate(foundation_steps):
        week_num += 1
        monday = week1 + timedelta(weeks=week_num - 1)
        n_days = min(params.days_per_week, ab["max_foundation_days"])
        f_offsets, _ = DAY_PATTERNS[max(3, n_days)]
        boss = PLANET_BY_PHASE["foundation"]["boss"]
        for off in f_offsets:
            workouts.append(_runwalk_workout(day_for(monday, off), week_num, step, long=(off == 0), boss=boss))
        if n_strength:
            for sd in strength_days(monday, f_offsets, min(n_strength, 1)):
                workouts.append(_strength(sd, week_num, "foundation"))
        weekly.append({"week": week_num, "phase": "foundation", "cutback": False})

    # Progressive weeks (base/build/peak)
    for j in range(progressive_weeks):
        week_num += 1
        monday = week1 + timedelta(weeks=week_num - 1)
        phase = prog_phase[j]
        boss = PLANET_BY_PHASE[phase]["boss"]
        is_cut = cutback[j]
        if is_cut:
            lr = last_full_lr * CUTBACK_FACTOR
        else:
            lr = curve[step_i]
            step_i += 1
            last_full_lr = lr
        easy_km = max(3.5, 0.22 * lr + 2)
        q_km = max(4.0, 0.30 * lr + 2)
        if is_cut:
            easy_km *= 0.8
            q_km *= 0.8

        if phase == "base":
            q_kind = "hills" if (j >= n_base / 2 and j % 2 == 1) else "strides"
        elif phase == "build":
            q_kind = "tempo" if j % 2 == 0 else ("fartlek" if params.ability in {"couch", "returning"} else "intervals")
            if j % 2 == 1 and params.ability not in {"couch", "returning"} and j % 4 == 3:
                q_kind = "hills"
        else:
            q_kind = "tempo" if j % 2 == 0 else "intervals"
        if is_cut:
            q_kind = "strides"

        mp_km = 0.0
        if phase == "peak" and not is_cut and j % 2 == 1:
            frac = 0.2 if params.ability in {"couch", "returning"} else 0.3
            mp_km = r05(min(10.0, lr * frac))

        easy_seq = 0
        for off in offsets:
            day = day_for(monday, off)
            if off == 0:
                workouts.append(_long(day, week_num, phase, lr, boss, mp_km))
            elif off == quality_offset:
                if q_kind == "strides":
                    workouts.append(_strides(day, week_num, phase, q_km))
                else:
                    workouts.append(_quality(day, week_num, phase, q_km, q_kind, params.ability))
            else:
                factor = [1.0, 0.8, 1.0, 0.7][easy_seq % 4]
                if off == -1:
                    factor = 0.7  # short run the day before the long run
                workouts.append(_easy(day, week_num, phase, max(3.0, easy_km * factor)))
                easy_seq += 1
        for sd in strength_days(monday, offsets, n_strength):
            workouts.append(_strength(sd, week_num, phase))
        weekly.append({"week": week_num, "phase": phase, "cutback": is_cut})

    # Taper weeks (excluding race week)
    taper_factors = [(0.75, 0.85), (0.55, 0.7)][-(taper_weeks - 1):] if taper_weeks > 1 else []
    boss = PLANET_BY_PHASE["taper"]["boss"]
    for _t, (lr_f, other_f) in enumerate(taper_factors):
        week_num += 1
        monday = week1 + timedelta(weeks=week_num - 1)
        lr = peak_lr * lr_f
        easy_km = max(3.0, (0.22 * peak_lr + 2) * other_f)
        q_km = max(4.0, (0.30 * peak_lr + 2) * other_f)
        easy_seq = 0
        for off in offsets:
            day = day_for(monday, off)
            if off == 0:
                workouts.append(_long(day, week_num, "taper", lr, boss))
            elif off == quality_offset:
                workouts.append(_quality(day, week_num, "taper", q_km, "tempo", params.ability))
            else:
                factor = 0.7 if off == -1 else [1.0, 0.8][easy_seq % 2]
                workouts.append(_easy(day, week_num, "taper", max(3.0, easy_km * factor)))
                easy_seq += 1
        for sd in strength_days(monday, offsets, min(n_strength, 1)):
            workouts.append(_strength(sd, week_num, "taper"))
        weekly.append({"week": week_num, "phase": "taper", "cutback": False})

    # Race week
    week_num += 1
    race_cutoff = params.race_date - timedelta(days=5)
    workouts = [w for w in workouts if w["date"] < race_cutoff]
    rd = params.race_date
    workouts.append(_strides(rd - timedelta(days=5), week_num, "race", 5.0))
    workouts.append(
        _wk(
            day=rd - timedelta(days=2), week=week_num, phase="race", kind="shakeout", title="Pre-flight Check", km=3.0,
            instructions="3 km very easy with 3 × 15 s relaxed strides. Lay out your gear tonight.",
            structure={"zone": "easy"},
        )
    )
    workouts.append(
        _wk(
            day=rd, week=week_num, phase="race", kind="race", title="The Final Jump: Marathon", intensity="race",
            km=MARATHON_KM,
            instructions=(
                "42.195 km. Start 10–15 s/km slower than goal pace for the first 5 km, fuel every 30–40 min "
                "from the start, and save your surge for after 32 km."
            ),
            structure={"zone": "marathon"},
        )
    )
    weekly.append({"week": week_num, "phase": "race", "cutback": False})

    if calibration_day is not None:
        first_phase = "foundation" if foundation_steps else "base"
        if foundation_steps:
            cal = _runwalk_workout(calibration_day, 0, foundation_steps[0])
        else:
            cal = _easy(calibration_day, 0, first_phase, 5.0 if params.ability == "base" else 7.0)
        cal["title"] = "Calibration Flight"
        cal["instructions"] += " This first flight calibrates your droid — note how it feels, no heroics."
        workouts.append(cal)

    # Drop anything before the start date, align week numbers to calendar weeks, sort.
    workouts = [w for w in workouts if w["date"] >= params.start_date]
    for w in workouts:
        w["week_index"] = (monday_of(w["date"]) - week1).days // 7 + 1
    workouts.sort(key=lambda w: (w["date"], w["kind"] == "strength"))
    for wk in weekly:
        items = [w for w in workouts if w["week_index"] == wk["week"]]
        wk["start"] = (week1 + timedelta(weeks=wk["week"] - 1)).isoformat()
        wk["planet"] = PLANET_BY_PHASE[wk["phase"]]["code"]
        wk["km"] = round(sum(w["target_distance_km"] or 0 for w in items if w["kind"] != "strength"), 1)
        longs = [w["target_distance_km"] or 0 for w in items if w["kind"] in ("long", "race")]
        wk["long_run_km"] = max(longs) if longs else 0

    phases = []
    for wk in weekly:
        if phases and phases[-1]["phase"] == wk["phase"]:
            phases[-1]["end_week"] = wk["week"]
        else:
            phases.append({"phase": wk["phase"], "planet": wk["planet"], "start_week": wk["week"], "end_week": wk["week"]})

    training_weeks = [w for w in weekly if w["phase"] != "race"]
    phase_targets: dict[str, int] = {}
    for w in workouts:
        if w["kind"] in RUN_KINDS:
            phase_targets[w["phase"]] = phase_targets.get(w["phase"], 0) + 1
    summary = {
        "weeks": total_weeks,
        "start_date": params.start_date.isoformat(),
        "race_date": params.race_date.isoformat(),
        "ability": params.ability,
        "recommended_weeks": recommended,
        "total_km": round(sum(w["target_distance_km"] or 0 for w in workouts if w["kind"] != "strength"), 1),
        "peak_long_run_km": max((w["long_run_km"] for w in training_weeks), default=0),
        "peak_week_km": max((w["km"] for w in training_weeks), default=0),
        "foundation_weeks": foundation_weeks,
        "phases": phases,
        "weekly": weekly,
        "warnings": warnings,
        "paces": paces,
        "goal_time_sec": params.goal_time_sec,
        "focus": "marathon",
        # Run missions per phase when the plan was made: planet progress keeps this denominator
        # even after future missions are replaced (e.g. by the Forge), so it can't be gamed.
        "phase_targets": phase_targets,
    }
    return {"summary": summary, "workouts": workouts}
