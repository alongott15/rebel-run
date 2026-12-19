"""iCalendar feed of planned missions — subscribe from the iPhone Calendar app
for native reminders without push notifications."""

from __future__ import annotations

from collections.abc import Iterable
from datetime import date, datetime, timedelta

from ..models import PlannedWorkout, utcnow

KIND_EMOJI = {
    "runwalk": "🏜️", "easy": "🛰️", "strides": "🚀", "long": "👾", "tempo": "⚡", "intervals": "✴️",
    "fartlek": "☄️", "hills": "⛰️", "shakeout": "🔧", "race": "🏆", "strength": "🛠️", "trial": "🏅",
}


def _escape(text: str) -> str:
    return (
        text.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\r\n", "\\n").replace("\n", "\\n")
    )


def _fold(line: str) -> str:
    """Fold lines longer than 75 octets (RFC 5545 §3.1)."""
    raw = line.encode("utf-8")
    if len(raw) <= 75:
        return line
    parts: list[str] = []
    cur = b""
    for ch in line:
        b = ch.encode("utf-8")
        if len(cur) + len(b) > (75 if not parts else 74):
            parts.append(cur.decode("utf-8"))
            cur = b""
        cur += b
    parts.append(cur.decode("utf-8"))
    return "\r\n ".join(parts)


def _fmt_local(dt: datetime) -> str:
    return dt.strftime("%Y%m%dT%H%M%S")


def _estimate_minutes(w: PlannedWorkout) -> int:
    if w.target_duration_sec:
        return max(15, round(w.target_duration_sec / 60))
    if w.target_distance_km:
        return max(20, round(w.target_distance_km * 7))
    return 30


def build_calendar(workouts: Iterable[PlannedWorkout], reminder_time: str, app_origin: str) -> str:
    hh, mm = (int(x) for x in reminder_time.split(":"))
    stamp = utcnow().strftime("%Y%m%dT%H%M%SZ")
    lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Rebel Run//Marathon Quest//EN",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        "X-WR-CALNAME:Rebel Run Missions",
        "X-WR-CALDESC:Your marathon quest missions",
        "REFRESH-INTERVAL;VALUE=DURATION:PT6H",
        "X-PUBLISHED-TTL:PT6H",
    ]
    for w in workouts:
        if w.status == "skipped":
            continue
        start = datetime.combine(w.date, datetime.min.time()).replace(hour=hh, minute=mm)
        end = start + timedelta(minutes=_estimate_minutes(w))
        target = ""
        if w.target_distance_km and w.phase != "foundation":
            target = f" · {w.target_distance_km:g} km"
        elif w.target_duration_sec:
            target = f" · {round(w.target_duration_sec / 60)} min"
        summary = f"{KIND_EMOJI.get(w.kind, '🛰️')} {w.title}{target}"
        desc = f"{w.briefing}\n\n{w.instructions}\n\nOpen Rebel Run: {app_origin}/missions/{w.id}"
        lines += [
            "BEGIN:VEVENT",
            f"UID:{w.id}@rebelrun",
            f"DTSTAMP:{stamp}",
            f"DTSTART:{_fmt_local(start)}",
            f"DTEND:{_fmt_local(end)}",
            f"SUMMARY:{_escape(summary)}",
            f"DESCRIPTION:{_escape(desc)}",
            f"URL:{app_origin}/missions/{w.id}",
            "BEGIN:VALARM",
            "ACTION:DISPLAY",
            f"DESCRIPTION:{_escape(w.title)}",
            "TRIGGER:-PT15M",
            "END:VALARM",
            "END:VEVENT",
        ]
    lines.append("END:VCALENDAR")
    return "\r\n".join(_fold(line) for line in lines) + "\r\n"


def feed_window_start(today: date) -> date:
    return today - timedelta(days=14)
