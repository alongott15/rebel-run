"""Database models.

All user-owned resources use random UUID primary keys and carry a ``user_id``
so every query can (and must) be scoped to the authenticated user.
Timestamps are stored as naive UTC datetimes.
"""

from __future__ import annotations

import secrets
import uuid
from datetime import UTC, date, datetime
from typing import Any

from sqlalchemy import (
    JSON,
    Boolean,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    LargeBinary,
    String,
    Text,
    UniqueConstraint,
    event,
)
from sqlalchemy import false as sa_false
from sqlalchemy import true as sa_true
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .extensions import db


def new_id() -> str:
    return str(uuid.uuid4())


def utcnow() -> datetime:
    return datetime.now(UTC).replace(tzinfo=None)


def iso(dt: datetime | None) -> str | None:
    return dt.replace(microsecond=0).isoformat() + "Z" if dt else None


@event.listens_for(Engine, "connect")
def _sqlite_pragmas(dbapi_connection, _record):  # pragma: no cover - driver specific
    if dbapi_connection.__class__.__module__.startswith("sqlite3"):
        cur = dbapi_connection.cursor()
        cur.execute("PRAGMA foreign_keys=ON")
        cur.execute("PRAGMA journal_mode=WAL")
        cur.close()


class User(db.Model):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    email: Mapped[str] = mapped_column(String(254), unique=True, index=True)
    password_hash: Mapped[str | None] = mapped_column(String(255))
    display_name: Mapped[str] = mapped_column(String(40))
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    last_login_at: Mapped[datetime | None] = mapped_column(DateTime)
    failed_login_count: Mapped[int] = mapped_column(Integer, default=0)
    locked_until: Mapped[datetime | None] = mapped_column(DateTime)
    # Opaque, random WebAuthn user handle (never the email or DB id).
    webauthn_user_handle: Mapped[bytes] = mapped_column(
        LargeBinary(64), unique=True, default=lambda: secrets.token_bytes(32)
    )
    calendar_token_hash: Mapped[str | None] = mapped_column(String(64), unique=True, index=True)

    profile: Mapped[Profile] = relationship(
        back_populates="user", uselist=False, cascade="all, delete-orphan"
    )
    sessions: Mapped[list[AuthSession]] = relationship(cascade="all, delete-orphan", back_populates="user")
    passkeys: Mapped[list[PasskeyCredential]] = relationship(cascade="all, delete-orphan", back_populates="user")
    plans: Mapped[list[Plan]] = relationship(cascade="all, delete-orphan", back_populates="user")
    runs: Mapped[list[Run]] = relationship(cascade="all, delete-orphan", back_populates="user")
    audit_events: Mapped[list[AuditEvent]] = relationship(cascade="all, delete-orphan", back_populates="user")
    unlocks: Mapped[list[Unlock]] = relationship(cascade="all, delete-orphan", back_populates="user")
    spotify: Mapped[SpotifyLink | None] = relationship(cascade="all, delete-orphan", back_populates="user", uselist=False)
    oauth_states: Mapped[list[OAuthState]] = relationship(cascade="all, delete-orphan", back_populates="user")
    checkins: Mapped[list[CheckIn]] = relationship(cascade="all, delete-orphan", back_populates="user")
    body_entries: Mapped[list[BodyEntry]] = relationship(cascade="all, delete-orphan", back_populates="user")
    training_sessions: Mapped[list[TrainingSession]] = relationship(cascade="all, delete-orphan", back_populates="user")
    trials: Mapped[list[FitnessTrial]] = relationship(cascade="all, delete-orphan", back_populates="user")
    step_days: Mapped[list[StepDay]] = relationship(cascade="all, delete-orphan", back_populates="user")


def _default_ship() -> dict[str, str]:
    return {"hull": "scout", "engine": "standard", "paint": "rebel"}


class Profile(db.Model):
    __tablename__ = "profiles"

    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    units: Mapped[str] = mapped_column(String(2), default="km")
    blade_color: Mapped[str] = mapped_column(String(16), default="cyan")
    ability: Mapped[str] = mapped_column(String(16), default="returning")
    days_per_week: Mapped[int] = mapped_column(Integer, default=4)
    long_run_day: Mapped[int] = mapped_column(Integer, default=5)  # 0=Mon .. 6=Sun
    race_date: Mapped[date | None] = mapped_column(Date)
    race_name: Mapped[str | None] = mapped_column(String(80))
    goal_time_sec: Mapped[int | None] = mapped_column(Integer)
    recent_5k_sec: Mapped[int | None] = mapped_column(Integer)
    timezone: Mapped[str] = mapped_column(String(64), default="UTC")
    reminder_time: Mapped[str] = mapped_column(String(5), default="07:00")
    onboarded: Mapped[bool] = mapped_column(Boolean, default=False)
    intro_seen: Mapped[bool] = mapped_column(Boolean, default=False)
    # Hangar loadout and story progress
    droid_skin: Mapped[str | None] = mapped_column(String(16), default="classic")
    title: Mapped[str | None] = mapped_column(String(32), default="title_recruit")
    ship: Mapped[dict[str, str] | None] = mapped_column(JSON, default=_default_ship)
    story_seen: Mapped[list[str] | None] = mapped_column(JSON, default=list)
    # Weight-loss journey (off until the pilot turns it on). Health data: only ever shown to its owner.
    body_enabled: Mapped[bool] = mapped_column(Boolean, default=False, server_default=sa_false())
    body_display: Mapped[str] = mapped_column(String(8), default="numbers", server_default="numbers")  # numbers | trend
    height_cm: Mapped[float | None] = mapped_column(Float)
    birth_year: Mapped[int | None] = mapped_column(Integer)
    sex: Mapped[str | None] = mapped_column(String(8))  # female | male | None (not given)
    goal_weight_kg: Mapped[float | None] = mapped_column(Float)
    goal_rate_kg_week: Mapped[float | None] = mapped_column(Float)
    goal_set_on: Mapped[date | None] = mapped_column(Date)
    # Training focus: the marathon plan, or the Forge (bodyweight first, a few easy runs).
    training_focus: Mapped[str] = mapped_column(String(12), default="marathon", server_default="marathon")
    forge_days: Mapped[int] = mapped_column(Integer, default=4, server_default="4")
    forge_runs: Mapped[int] = mapped_column(Integer, default=2, server_default="2")
    forge_minutes: Mapped[int] = mapped_column(Integer, default=30, server_default="30")
    forge_jumps: Mapped[bool] = mapped_column(Boolean, default=True, server_default=sa_true())
    forge_levels: Mapped[dict[str, int] | None] = mapped_column(JSON)
    forge_start: Mapped[date | None] = mapped_column(Date)  # Monday the current Forge program began
    # Daily steps goal (auto-adjusted weekly unless the pilot sets it by hand).
    steps_goal: Mapped[int | None] = mapped_column(Integer)
    steps_goal_auto: Mapped[bool] = mapped_column(Boolean, default=True, server_default=sa_true())
    steps_goal_set_on: Mapped[date | None] = mapped_column(Date)  # last weekly review
    steps_goal_started: Mapped[date | None] = mapped_column(Date)  # days from here on count toward the goal
    # Weekly mission report: Monday of the last report the pilot opened.
    report_seen: Mapped[date | None] = mapped_column(Date)
    # Heat-aware run timing: a city chosen by the pilot (coordinates rounded to ~1 km, never GPS).
    weather_city: Mapped[str | None] = mapped_column(String(120))
    weather_lat: Mapped[float | None] = mapped_column(Float)
    weather_lon: Mapped[float | None] = mapped_column(Float)

    user: Mapped[User] = relationship(back_populates="profile")


class AuthSession(db.Model):
    __tablename__ = "auth_sessions"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    csrf_token: Mapped[str] = mapped_column(String(64))
    auth_method: Mapped[str] = mapped_column(String(16), default="password")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    last_seen_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    expires_at: Mapped[datetime] = mapped_column(DateTime)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime)
    user_agent: Mapped[str | None] = mapped_column(String(200))
    ip: Mapped[str | None] = mapped_column(String(64))

    user: Mapped[User] = relationship(back_populates="sessions")


class PasskeyCredential(db.Model):
    __tablename__ = "passkeys"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    credential_id: Mapped[bytes] = mapped_column(LargeBinary(1024), unique=True, index=True)
    public_key: Mapped[bytes] = mapped_column(LargeBinary(2048))
    sign_count: Mapped[int] = mapped_column(Integer, default=0)
    transports: Mapped[str | None] = mapped_column(String(120))
    name: Mapped[str] = mapped_column(String(60), default="Passkey")
    backed_up: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    last_used_at: Mapped[datetime | None] = mapped_column(DateTime)

    user: Mapped[User] = relationship(back_populates="passkeys")


class WebAuthnChallenge(db.Model):
    """Single-use, short-lived WebAuthn challenges (bound to an httpOnly cookie)."""

    __tablename__ = "webauthn_challenges"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    handle_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    user_id: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    purpose: Mapped[str] = mapped_column(String(16))
    challenge: Mapped[bytes] = mapped_column(LargeBinary(128))
    expires_at: Mapped[datetime] = mapped_column(DateTime)


class Plan(db.Model):
    __tablename__ = "plans"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    start_date: Mapped[date] = mapped_column(Date)
    race_date: Mapped[date] = mapped_column(Date)
    weeks: Mapped[int] = mapped_column(Integer)
    params: Mapped[dict[str, Any]] = mapped_column(JSON, default=dict)
    summary: Mapped[dict[str, Any]] = mapped_column(JSON, default=dict)

    user: Mapped[User] = relationship(back_populates="plans")
    workouts: Mapped[list[PlannedWorkout]] = relationship(
        cascade="all, delete-orphan", back_populates="plan", order_by="PlannedWorkout.date"
    )


class PlannedWorkout(db.Model):
    __tablename__ = "planned_workouts"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    plan_id: Mapped[str] = mapped_column(ForeignKey("plans.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    date: Mapped[date] = mapped_column(Date, index=True)
    week_index: Mapped[int] = mapped_column(Integer)
    phase: Mapped[str] = mapped_column(String(16))
    kind: Mapped[str] = mapped_column(String(16))
    title: Mapped[str] = mapped_column(String(80))
    briefing: Mapped[str] = mapped_column(Text, default="")
    instructions: Mapped[str] = mapped_column(Text, default="")
    intensity: Mapped[str] = mapped_column(String(16), default="easy")
    target_distance_km: Mapped[float | None] = mapped_column(Float)
    target_duration_sec: Mapped[int | None] = mapped_column(Integer)
    structure: Mapped[dict[str, Any] | None] = mapped_column(JSON)
    status: Mapped[str] = mapped_column(String(16), default="planned")  # planned | skipped

    plan: Mapped[Plan] = relationship(back_populates="workouts")
    run: Mapped[Run | None] = relationship(back_populates="workout", uselist=False)


class Run(db.Model):
    __tablename__ = "runs"
    __table_args__ = (UniqueConstraint("user_id", "client_id", name="uq_runs_user_client"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    client_id: Mapped[str] = mapped_column(String(64), default=new_id)
    started_at: Mapped[datetime] = mapped_column(DateTime, index=True)
    local_date: Mapped[date] = mapped_column(Date, index=True)
    distance_m: Mapped[float] = mapped_column(Float)
    duration_sec: Mapped[int] = mapped_column(Integer)
    elapsed_sec: Mapped[int | None] = mapped_column(Integer)
    source: Mapped[str] = mapped_column(String(16), default="manual")  # manual | gps | gpx
    rpe: Mapped[int | None] = mapped_column(Integer)
    notes: Mapped[str | None] = mapped_column(Text)
    route_polyline: Mapped[str | None] = mapped_column(Text)
    elevation_gain_m: Mapped[float | None] = mapped_column(Float)
    avg_hr: Mapped[int | None] = mapped_column(Integer)
    splits: Mapped[list[int] | None] = mapped_column(JSON)
    # Did the pilot eat enough before/during this run? (asked after long runs)
    fueled: Mapped[bool | None] = mapped_column(Boolean)
    workout_id: Mapped[str | None] = mapped_column(
        ForeignKey("planned_workouts.id", ondelete="SET NULL"), unique=True
    )
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    user: Mapped[User] = relationship(back_populates="runs")
    workout: Mapped[PlannedWorkout | None] = relationship(back_populates="run")


class AuditEvent(db.Model):
    __tablename__ = "audit_events"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str | None] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    event: Mapped[str] = mapped_column(String(40))
    ip: Mapped[str | None] = mapped_column(String(64))
    user_agent: Mapped[str | None] = mapped_column(String(200))
    detail: Mapped[dict[str, Any] | None] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)

    user: Mapped[User | None] = relationship(back_populates="audit_events")


class Unlock(db.Model):
    """A hangar item bought with credits (free items are never stored)."""

    __tablename__ = "unlocks"
    __table_args__ = (UniqueConstraint("user_id", "item_code", name="uq_unlocks_user_item"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    item_code: Mapped[str] = mapped_column(String(40))
    cost: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    user: Mapped[User] = relationship(back_populates="unlocks")


class CheckIn(db.Model):
    """Daily recovery check-in ("med-bay scan")."""

    __tablename__ = "checkins"
    __table_args__ = (UniqueConstraint("user_id", "date", name="uq_checkins_user_date"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    date: Mapped[date] = mapped_column(Date, index=True)
    sleep: Mapped[int] = mapped_column(Integer)      # 1 (terrible) .. 5 (great)
    soreness: Mapped[int] = mapped_column(Integer)   # 1 (none) .. 5 (very sore)
    energy: Mapped[int] = mapped_column(Integer)     # 1 (drained) .. 5 (charged)
    pain: Mapped[bool] = mapped_column(Boolean, default=False)
    note: Mapped[str | None] = mapped_column(String(280))
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    user: Mapped[User] = relationship(back_populates="checkins")


class SpotifyLink(db.Model):
    """A connected Spotify account. Tokens are encrypted at rest and never sent to the browser."""

    __tablename__ = "spotify_links"

    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    spotify_user_id: Mapped[str] = mapped_column(String(128))
    display_name: Mapped[str | None] = mapped_column(String(120))
    product: Mapped[str | None] = mapped_column(String(20))
    scopes: Mapped[str] = mapped_column(String(400), default="")
    access_token_enc: Mapped[str] = mapped_column(Text)
    refresh_token_enc: Mapped[str] = mapped_column(Text)
    expires_at: Mapped[datetime] = mapped_column(DateTime)
    settings: Mapped[dict[str, Any] | None] = mapped_column(JSON, default=dict)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    user: Mapped[User] = relationship(back_populates="spotify")


class OAuthState(db.Model):
    """Single-use OAuth state + PKCE verifier, bound to the user who started the flow."""

    __tablename__ = "oauth_states"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    state_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    provider: Mapped[str] = mapped_column(String(16))
    client: Mapped[str] = mapped_column(String(8), default="web")  # web | ios
    handoff_hash: Mapped[str | None] = mapped_column(String(64), index=True)
    binding_hash: Mapped[str | None] = mapped_column(String(64))
    verifier_enc: Mapped[str] = mapped_column(Text)
    expires_at: Mapped[datetime] = mapped_column(DateTime)

    user: Mapped[User] = relationship(back_populates="oauth_states")


class BodyEntry(db.Model):
    """One weigh-in per day (the latest one that day wins)."""

    __tablename__ = "body_entries"
    __table_args__ = (UniqueConstraint("user_id", "date", name="uq_body_entries_user_date"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    date: Mapped[date] = mapped_column(Date, index=True)
    weight_kg: Mapped[float] = mapped_column(Float)
    waist_cm: Mapped[float | None] = mapped_column(Float)
    source: Mapped[str] = mapped_column(String(8), default="manual")  # manual | health
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    user: Mapped[User] = relationship(back_populates="body_entries")


class TrainingSession(db.Model):
    """A guided bodyweight strength or mobility session."""

    __tablename__ = "training_sessions"
    __table_args__ = (UniqueConstraint("user_id", "client_id", name="uq_training_sessions_user_client"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    client_id: Mapped[str] = mapped_column(String(64), default=new_id)
    kind: Mapped[str] = mapped_column(String(12))  # strength | mobility
    routine: Mapped[str] = mapped_column(String(32))
    level: Mapped[int] = mapped_column(Integer, default=1)
    started_at: Mapped[datetime] = mapped_column(DateTime, index=True)
    local_date: Mapped[date] = mapped_column(Date, index=True)
    duration_sec: Mapped[int] = mapped_column(Integer)
    rpe: Mapped[int | None] = mapped_column(Integer)
    workout_id: Mapped[str | None] = mapped_column(ForeignKey("planned_workouts.id", ondelete="SET NULL"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    user: Mapped[User] = relationship(back_populates="training_sessions")



class FitnessTrial(db.Model):
    """A monthly Forge fitness trial: push-ups, 60-second squats, plank hold, step-test pulse."""

    __tablename__ = "fitness_trials"
    __table_args__ = (UniqueConstraint("user_id", "client_id", name="uq_fitness_trials_user_client"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    client_id: Mapped[str] = mapped_column(String(64), default=new_id)
    date: Mapped[date] = mapped_column(Date, index=True)
    started_at: Mapped[datetime] = mapped_column(DateTime)
    pushup_variant: Mapped[str] = mapped_column(String(8))  # wall | incline | knee | full
    pushups: Mapped[int] = mapped_column(Integer)
    squats: Mapped[int] = mapped_column(Integer)
    plank_sec: Mapped[int] = mapped_column(Integer)
    recovery_hr: Mapped[int | None] = mapped_column(Integer)  # beats per minute after the step test
    baseline: Mapped[bool] = mapped_column(Boolean, default=False)
    levels_before: Mapped[dict[str, int]] = mapped_column(JSON, default=dict)
    levels_after: Mapped[dict[str, int]] = mapped_column(JSON, default=dict)
    workout_id: Mapped[str | None] = mapped_column(ForeignKey("planned_workouts.id", ondelete="SET NULL"), index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    user: Mapped[User] = relationship(back_populates="trials")


class StepDay(db.Model):
    """Daily step count (from Apple Health or typed in), with the goal that applied that day."""

    __tablename__ = "step_days"
    __table_args__ = (UniqueConstraint("user_id", "date", name="uq_step_days_user_date"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    date: Mapped[date] = mapped_column(Date, index=True)
    steps: Mapped[int] = mapped_column(Integer)
    goal: Mapped[int | None] = mapped_column(Integer)
    source: Mapped[str] = mapped_column(String(8), default="manual")  # manual | health
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    user: Mapped[User] = relationship(back_populates="step_days")
