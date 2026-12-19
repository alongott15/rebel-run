"""Weekly mission report."""

from __future__ import annotations

from datetime import date, timedelta

from flask import Blueprint, jsonify, request

from ..extensions import db
from ..schemas import ReportSeenIn
from ..security.sessions import current_user, login_required
from ..services import report as report_svc
from .common import ApiError, parse

bp = Blueprint("report", __name__, url_prefix="/api/report")


def _check_week(user, start: date, now) -> None:
    if start.weekday() != 0:
        raise ApiError(400, "invalid_date", "Reports start on a Monday.")
    if start > report_svc.latest_week(now):
        raise ApiError(400, "invalid_date", "That week's report isn't ready yet. Reports arrive on Sunday evening.")
    if start < report_svc.earliest_week(user):
        raise ApiError(400, "invalid_date", "There's no report for a week before you enlisted.")


@bp.get("/week")
@login_required
def week():
    user = current_user()
    now = report_svc.now_local(user)
    raw = request.args.get("start")
    try:
        start = date.fromisoformat(raw) if raw else report_svc.latest_week(now)
    except ValueError as exc:
        raise ApiError(400, "invalid_date", "Use a YYYY-MM-DD date.") from exc
    if raw is None and start < report_svc.earliest_week(user):
        # Still in the first week: the first report arrives on its Sunday evening.
        first = report_svc.earliest_week(user)
        return jsonify({"report": None, "first_report_on": (first + timedelta(days=6)).isoformat()})
    _check_week(user, start, now)
    return jsonify({"report": report_svc.build(user, start, now)})


@bp.post("/seen")
@login_required
def seen():
    user = current_user()
    data = parse(ReportSeenIn)
    _check_week(user, data.start, report_svc.now_local(user))
    p = user.profile
    if p.report_seen is None or data.start > p.report_seen:
        p.report_seen = data.start
        db.session.commit()
    return jsonify({"seen": p.report_seen.isoformat()})
