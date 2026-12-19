"""Request validation (Pydantic). Unknown fields are rejected everywhere."""

from __future__ import annotations

import re
from datetime import UTC, date, datetime, timedelta
from datetime import date as Date
from typing import Annotated, Literal
from zoneinfo import ZoneInfo

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator, model_validator

EMAIL_RE = re.compile(r"^[^@\s]{1,64}@[^@\s]{1,189}\.[^@\s]{2,63}$")
NAME_RE = re.compile(r"^[\w .'\-]{1,40}$", re.UNICODE)
UUID_RE = re.compile(r"^[0-9a-fA-F-]{8,64}$")
TIME_RE = re.compile(r"^(?:[01]\d|2[0-3]):[0-5]\d$")

Stripped = Annotated[str, StringConstraints(strip_whitespace=True)]
Password = Annotated[str, StringConstraints(min_length=1, max_length=128)]

BladeColor = Literal["cyan", "emerald", "violet", "amber", "crimson", "solar", "nebula", "frost"]
STORY_RE = re.compile(r"^(intro|arrive|liberate|finale)(_[a-z]{3,16})?$")
ITEM_RE = re.compile(r"^[a-z]+_[a-z0-9]+$")
Ability = Literal["couch", "returning", "base", "trained"]


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid")


def _email(v: str) -> str:
    v = v.strip().lower()
    if len(v) > 254 or not EMAIL_RE.match(v):
        raise ValueError("Enter a valid email address.")
    return v


def _name(v: str) -> str:
    v = " ".join(v.split())
    if not NAME_RE.match(v):
        raise ValueError("Use 1–40 letters, numbers, spaces or - . ' _")
    return v


class RegisterIn(Strict):
    email: str
    password: Password
    display_name: str
    invite_code: Stripped | None = Field(default=None, max_length=128)

    _v_email = field_validator("email")(_email)
    _v_name = field_validator("display_name")(_name)


class LoginIn(Strict):
    email: str = Field(max_length=254)
    password: Password

    @field_validator("email")
    @classmethod
    def _lower(cls, v: str) -> str:
        return v.strip().lower()


class PasswordChangeIn(Strict):
    current_password: Password
    new_password: Password


class PasswordConfirmIn(Strict):
    password: Password


class PasskeyRegisterOptionsIn(Strict):
    password: Password


class PasskeyRegisterVerifyIn(Strict):
    credential: dict
    name: Stripped = Field(default="Passkey", min_length=1, max_length=60)


class PasskeyLoginVerifyIn(Strict):
    credential: dict


def _tz(v: str) -> str:
    try:
        ZoneInfo(v)
    except Exception as exc:  # noqa: BLE001
        raise ValueError("Unknown time zone.") from exc
    return v


class ProfileIn(Strict):
    display_name: str | None = None
    units: Literal["km", "mi"] | None = None
    blade_color: BladeColor | None = None
    timezone: str | None = Field(default=None, max_length=64)
    reminder_time: str | None = None
    intro_seen: bool | None = None

    _v_name = field_validator("display_name")(lambda v: _name(v) if v is not None else v)
    _v_tz = field_validator("timezone")(lambda v: _tz(v) if v is not None else v)

    @field_validator("reminder_time")
    @classmethod
    def _time(cls, v: str | None) -> str | None:
        if v is not None and not TIME_RE.match(v):
            raise ValueError("Use HH:MM (24h).")
        return v


class PlanIn(Strict):
    race_date: date
    race_name: Stripped | None = Field(default=None, max_length=80)
    ability: Ability
    days_per_week: int = Field(ge=3, le=6)
    long_run_day: int = Field(ge=0, le=6)
    recent_5k_sec: int | None = Field(default=None, ge=12 * 60, le=75 * 60)
    goal_time_sec: int | None = Field(default=None, ge=2 * 3600, le=8 * 3600)
    strength: bool = True


Point = tuple[float, float, int]  # lat, lon, ms since run start


class RunIn(Strict):
    client_id: str | None = Field(default=None, max_length=64)
    started_at: datetime
    distance_km: float = Field(gt=0, le=250)
    duration_sec: int = Field(ge=30, le=24 * 3600)
    elapsed_sec: int | None = Field(default=None, ge=0, le=48 * 3600)
    source: Literal["manual", "gps"] = "manual"
    rpe: int | None = Field(default=None, ge=1, le=10)
    notes: str | None = Field(default=None, max_length=2000)
    workout_id: str | None = Field(default=None, max_length=64)
    segments: list[list[Point]] | None = None
    fueled: bool | None = None

    @field_validator("client_id", "workout_id")
    @classmethod
    def _ids(cls, v: str | None) -> str | None:
        if v is not None and not UUID_RE.match(v):
            raise ValueError("Invalid identifier.")
        return v

    @field_validator("started_at")
    @classmethod
    def _utc(cls, v: datetime) -> datetime:
        if v.tzinfo is None:
            v = v.replace(tzinfo=UTC)
        v = v.astimezone(UTC).replace(tzinfo=None)
        now = datetime.now(UTC).replace(tzinfo=None)
        if v > now + timedelta(hours=1):
            raise ValueError("Start time is in the future.")
        if v.year < 2000:
            raise ValueError("Start time is too far in the past.")
        return v

    @model_validator(mode="after")
    def _plausible(self) -> RunIn:
        speed_kmh = self.distance_km / (self.duration_sec / 3600)
        if speed_kmh > 25:
            raise ValueError("That's faster than a starship — check the distance and duration.")
        if self.segments is not None:
            total = sum(len(s) for s in self.segments)
            if total > 30000 or len(self.segments) > 200:
                raise ValueError("Route has too many points.")
            for seg in self.segments:
                last_t = -1
                for lat, lon, t in seg:
                    if not (-90 <= lat <= 90 and -180 <= lon <= 180):
                        raise ValueError("Route contains invalid coordinates.")
                    if t < last_t or t < 0 or t > 48 * 3600 * 1000:
                        raise ValueError("Route timestamps must be increasing.")
                    last_t = t
        if self.notes is not None:
            self.notes = self.notes.strip() or None
        return self


class RunPatchIn(Strict):
    rpe: int | None = Field(default=None, ge=1, le=10)
    notes: str | None = Field(default=None, max_length=2000)
    workout_id: str | None = Field(default=None, max_length=64)
    unlink_workout: bool = False
    fueled: bool | None = None


class WorkoutPatchIn(Strict):
    date: Date | None = None
    status: Literal["planned", "skipped", "done"] | None = None


class CheckInIn(Strict):
    sleep: int = Field(ge=1, le=5)
    soreness: int = Field(ge=1, le=5)
    energy: int = Field(ge=1, le=5)
    pain: bool = False
    note: str | None = Field(default=None, max_length=280)

    @field_validator("note")
    @classmethod
    def _note(cls, v: str | None) -> str | None:
        return (v.strip() or None) if v is not None else None


class HangarActionIn(Strict):
    code: str = Field(max_length=40)

    @field_validator("code")
    @classmethod
    def _code(cls, v: str) -> str:
        if not ITEM_RE.match(v):
            raise ValueError("Invalid item.")
        return v


class StorySeenIn(Strict):
    code: str = Field(max_length=40)

    @field_validator("code")
    @classmethod
    def _code(cls, v: str) -> str:
        if not STORY_RE.match(v):
            raise ValueError("Invalid story event.")
        return v


SPOTIFY_URI_RE = re.compile(r"^spotify:(playlist|album|track):[A-Za-z0-9]{22}$")
SPOTIFY_IMAGE_RE = re.compile(
    r"^(https://[a-z0-9.-]+\.(scdn\.co|spotifycdn\.com)/[A-Za-z0-9/._~%-]+|data:image/(png|jpeg|svg\+xml);base64,[A-Za-z0-9+/=]+)$"
)


class SoundtrackItem(Strict):
    uri: str = Field(max_length=60)
    name: Stripped = Field(min_length=1, max_length=120)
    subtitle: Stripped | None = Field(default=None, max_length=120)
    image: str | None = Field(default=None, max_length=30000)

    @field_validator("uri")
    @classmethod
    def _uri(cls, v: str) -> str:
        if not SPOTIFY_URI_RE.match(v):
            raise ValueError("Not a Spotify playlist, album or track.")
        return v

    @field_validator("image")
    @classmethod
    def _img(cls, v: str | None) -> str | None:
        if v is not None and not SPOTIFY_IMAGE_RE.match(v):
            return None  # silently drop images from unexpected hosts
        return v


class SoundtrackIn(Strict):
    easy: SoundtrackItem | None = None
    long: SoundtrackItem | None = None
    quality: SoundtrackItem | None = None
    race: SoundtrackItem | None = None
    power: SoundtrackItem | None = None
    autoplay: bool = True
    shuffle: bool = True

    @model_validator(mode="after")
    def _kinds(self) -> SoundtrackIn:
        for slot in ("easy", "long", "quality", "race"):
            item = getattr(self, slot)
            if item is not None and item.uri.startswith("spotify:track:"):
                raise ValueError("Mission soundtracks must be playlists or albums.")
        if self.power is not None and not self.power.uri.startswith("spotify:track:"):
            raise ValueError("The power song must be a single track.")
        return self


class SpotifyPlayIn(Strict):
    slot: Literal["easy", "long", "quality", "race", "power"]


class SpotifyControlIn(Strict):
    action: Literal["pause", "resume", "next", "previous"]


# --------------------------------------------------------------------------- weight-loss journey


def _utc_past(v: datetime) -> datetime:
    if v.tzinfo is None:
        v = v.replace(tzinfo=UTC)
    v = v.astimezone(UTC).replace(tzinfo=None)
    now = datetime.now(UTC).replace(tzinfo=None)
    if v > now + timedelta(hours=1):
        raise ValueError("Start time is in the future.")
    if v.year < 2000:
        raise ValueError("Start time is too far in the past.")
    return v


class BodySettingsIn(Strict):
    """Partial update: only the fields sent are changed; send null to clear a value."""

    enabled: bool | None = None
    display: Literal["numbers", "trend"] | None = None
    height_cm: float | None = Field(default=None, ge=120, le=230)
    birth_year: int | None = Field(default=None, ge=1920)
    sex: Literal["female", "male"] | None = None
    goal_weight_kg: float | None = Field(default=None, ge=35, le=250)
    goal_rate_kg_week: float | None = Field(default=None, ge=0.1, le=0.75)

    @field_validator("birth_year")
    @classmethod
    def _adult(cls, v: int | None) -> int | None:
        if v is not None and v > datetime.now(UTC).year - 16:
            raise ValueError("Rebel Run's fuel plan is for adults (16+).")
        return v


class BodyEntryIn(Strict):
    date: Date | None = None
    weight_kg: float = Field(ge=30, le=300)
    waist_cm: float | None = Field(default=None, ge=40, le=200)


class BodyImportItem(Strict):
    date: Date
    weight_kg: float = Field(ge=30, le=300)


class BodyImportIn(Strict):
    entries: list[BodyImportItem] = Field(min_length=1, max_length=400)


class SessionIn(Strict):
    client_id: str | None = Field(default=None, max_length=64)
    routine: str = Field(max_length=32)
    level: int = Field(default=1, ge=1, le=6)
    started_at: datetime
    duration_sec: int = Field(ge=60, le=3 * 3600)
    rpe: int | None = Field(default=None, ge=1, le=10)
    workout_id: str | None = Field(default=None, max_length=64)

    @field_validator("client_id", "workout_id")
    @classmethod
    def _ids(cls, v: str | None) -> str | None:
        if v is not None and not UUID_RE.match(v):
            raise ValueError("Invalid identifier.")
        return v

    @field_validator("started_at")
    @classmethod
    def _utc(cls, v: datetime) -> datetime:
        return _utc_past(v)



class ForgeSettingsIn(Strict):
    """Partial update of the training focus and the Forge program settings."""

    focus: Literal["marathon", "bodyweight"] | None = None
    days: int | None = Field(default=None, ge=2, le=5)
    runs: int | None = Field(default=None, ge=0, le=3)
    minutes: Literal[20, 30, 40] | None = None
    jumps: bool | None = None


class ForgeLevelIn(Strict):
    pattern: Literal["squat", "lunge", "hinge", "push", "pull", "core", "side", "calf"]
    level: int = Field(ge=1, le=6)


class TrialIn(Strict):
    client_id: str | None = Field(default=None, max_length=64)
    started_at: datetime
    pushup_variant: Literal["wall", "incline", "knee", "full"]
    pushups: int = Field(ge=0, le=200)
    squats: int = Field(ge=0, le=120)
    plank_sec: int = Field(ge=0, le=1200)
    recovery_hr: int | None = Field(default=None, ge=40, le=220)
    workout_id: str | None = Field(default=None, max_length=64)

    @field_validator("client_id", "workout_id")
    @classmethod
    def _ids(cls, v: str | None) -> str | None:
        if v is not None and not UUID_RE.match(v):
            raise ValueError("Invalid identifier.")
        return v

    @field_validator("started_at")
    @classmethod
    def _utc(cls, v: datetime) -> datetime:
        return _utc_past(v)


class StepsIn(Strict):
    steps: int = Field(ge=0, le=150_000)


class StepsImportItem(Strict):
    date: Date
    steps: int = Field(ge=0, le=150_000)


class StepsImportIn(Strict):
    days: list[StepsImportItem] = Field(min_length=1, max_length=62)


class StepsSettingsIn(Strict):
    auto: bool | None = None
    goal: int | None = Field(default=None, ge=1000, le=30_000)


class ReportSeenIn(Strict):
    start: Date


PLACE_RE = re.compile(r"^[\w .,'()\-]{1,120}$", re.UNICODE)


class WeatherLocationIn(Strict):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
    lat: float = Field(ge=-90, le=90)
    lon: float = Field(ge=-180, le=180)

    @field_validator("name")
    @classmethod
    def _place(cls, v: str) -> str:
        v = " ".join(v.split())
        if not PLACE_RE.match(v):
            raise ValueError("Use a plain place name.")
        return v
