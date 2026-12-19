"""Application configuration.

Every setting can be overridden with an environment variable. Production refuses
to start with insecure defaults (missing SECRET_KEY, wildcard origins, etc.).
"""

from __future__ import annotations

import os
from datetime import timedelta
from pathlib import Path


def _bool(name: str, default: bool) -> bool:
    raw = os.environ.get(name)
    if raw is None:
        return default
    return raw.strip().lower() in {"1", "true", "yes", "on"}


def _int(name: str, default: int) -> int:
    raw = os.environ.get(name)
    return int(raw) if raw not in (None, "") else default


BASE_DIR = Path(__file__).resolve().parent.parent


def database_url(raw: str | None, default: str) -> str:
    """Normalise a database URL. Hosted Postgres providers (Neon, Render, Heroku…) hand out
    postgres:// or postgresql:// URLs; SQLAlchemy needs the psycopg (v3) driver named explicitly."""
    url = (raw or "").strip()
    if not url:
        return default
    for prefix in ("postgres://", "postgresql://"):
        if url.startswith(prefix):
            return "postgresql+psycopg://" + url[len(prefix):]
    return url


def engine_options(url: str) -> dict:
    opts: dict = {"pool_pre_ping": True}
    if url.startswith("postgresql"):
        # Serverless Postgres (e.g. Neon) suspends when idle and may sit behind a pooler:
        # recycle connections before the server drops them and skip server-side prepared statements.
        opts.update(pool_recycle=240, pool_size=5, max_overflow=5,
                    connect_args={"prepare_threshold": None, "connect_timeout": 20})
    return opts


def _origin() -> str:
    # Render sets RENDER_EXTERNAL_URL (https://<service>.onrender.com) for every web service.
    raw = os.environ.get("APP_ORIGIN") or os.environ.get("RENDER_EXTERNAL_URL") or "http://localhost:5173"
    return raw.strip().rstrip("/")


class Config:
    ENV_NAME = "base"

    SECRET_KEY = os.environ.get("SECRET_KEY", "")

    SQLALCHEMY_DATABASE_URI = database_url(
        os.environ.get("DATABASE_URL"), f"sqlite:///{BASE_DIR / 'instance' / 'rebelrun.db'}"
    )
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_ENGINE_OPTIONS = engine_options(SQLALCHEMY_DATABASE_URI)

    # Upload / body size cap (GPX files are the largest payloads).
    MAX_CONTENT_LENGTH = 6 * 1024 * 1024

    # Public origin the app is served from, e.g. https://rebelrun.example.com.
    # Used for WebAuthn (passkeys), Origin checks and calendar feed links.
    APP_ORIGIN = _origin()
    # Extra allowed origins (comma separated), e.g. the Vite dev server.
    EXTRA_ORIGINS = [o.strip() for o in os.environ.get("EXTRA_ORIGINS", "").split(",") if o.strip()]
    WEBAUTHN_RP_NAME = os.environ.get("WEBAUTHN_RP_NAME", "Rebel Run")

    # Cookies
    COOKIE_SECURE = _bool("COOKIE_SECURE", True)
    SESSION_COOKIE_NAME_BASE = "rebelrun_session"
    CSRF_COOKIE_NAME_BASE = "rebelrun_csrf"
    SESSION_IDLE_TIMEOUT = timedelta(days=_int("SESSION_IDLE_DAYS", 14))
    SESSION_ABSOLUTE_LIFETIME = timedelta(days=_int("SESSION_MAX_DAYS", 60))

    # Registration: "first_user" (only while no account exists), "invite", "open", "closed".
    REGISTRATION_MODE = os.environ.get("REGISTRATION_MODE", "first_user")
    INVITE_CODE = os.environ.get("INVITE_CODE", "")

    # Login throttling (per account, on top of per-IP rate limits).
    LOCKOUT_THRESHOLD = _int("LOCKOUT_THRESHOLD", 5)
    LOCKOUT_BASE_SECONDS = _int("LOCKOUT_BASE_SECONDS", 60)
    LOCKOUT_MAX_SECONDS = _int("LOCKOUT_MAX_SECONDS", 3600)

    # Rate limiting
    RATELIMIT_ENABLED = _bool("RATELIMIT_ENABLED", True)
    RATELIMIT_STORAGE_URI = os.environ.get("RATELIMIT_STORAGE_URI", "memory://")
    RATELIMIT_HEADERS_ENABLED = True

    # Number of reverse proxies in front of the app (Caddy = 1). Only then is
    # X-Forwarded-For trusted for client IPs.
    TRUSTED_PROXY_COUNT = _int("TRUSTED_PROXY_COUNT", 0)

    # Built frontend served by Flask in production.
    FRONTEND_DIST = Path(os.environ.get("FRONTEND_DIST", BASE_DIR.parent / "frontend" / "dist"))

    HSTS_ENABLED = _bool("HSTS_ENABLED", True)

    # Spotify (optional). Create an app at developer.spotify.com and add the
    # redirect URI  {APP_ORIGIN}/api/spotify/callback . Only the client ID is
    # needed: the authorization-code flow uses PKCE, no client secret.
    SPOTIFY_CLIENT_ID = os.environ.get("SPOTIFY_CLIENT_ID", "")
    SPOTIFY_ACCOUNTS_BASE = os.environ.get("SPOTIFY_ACCOUNTS_BASE", "https://accounts.spotify.com")
    SPOTIFY_API_BASE = os.environ.get("SPOTIFY_API_BASE", "https://api.spotify.com/v1")

    # Heat-aware run timing uses Open-Meteo (free, no key). WEATHER_ENABLED=false turns it off.
    WEATHER_ENABLED = _bool("WEATHER_ENABLED", True)
    WEATHER_API_BASE = os.environ.get("WEATHER_API_BASE", "https://api.open-meteo.com/v1")
    GEOCODING_API_BASE = os.environ.get("GEOCODING_API_BASE", "https://geocoding-api.open-meteo.com/v1")

    # Native iOS app IDs allowed to use this domain's passkeys, e.g. "ABCDE12345.run.rebel.app"
    # (Team ID + bundle ID). Served at /.well-known/apple-app-site-association.
    APPLE_APP_IDS = [a.strip() for a in os.environ.get("APPLE_APP_IDS", "").split(",") if a.strip()]

    @property
    def allowed_origins(self) -> set[str]:
        return {self.APP_ORIGIN.rstrip("/"), *[o.rstrip("/") for o in self.EXTRA_ORIGINS]}


class DevelopmentConfig(Config):
    ENV_NAME = "development"
    SECRET_KEY = os.environ.get("SECRET_KEY", "dev-only-insecure-secret-key-change-me")
    COOKIE_SECURE = _bool("COOKIE_SECURE", False)
    HSTS_ENABLED = False
    EXTRA_ORIGINS = Config.EXTRA_ORIGINS or ["http://localhost:5173", "http://127.0.0.1:5173"]


class TestingConfig(Config):
    ENV_NAME = "testing"
    TESTING = True
    SPOTIFY_CLIENT_ID = "test-client-id"
    SPOTIFY_ACCOUNTS_BASE = "https://accounts.spotify.test"
    SPOTIFY_API_BASE = "https://api.spotify.test/v1"
    WEATHER_API_BASE = "https://weather.test/v1"
    GEOCODING_API_BASE = "https://geocoding.test/v1"
    SECRET_KEY = "test-secret-key-that-is-long-enough-1234567890"  # noqa: S105  # nosec B105
    # Set TEST_DATABASE_URL to run the suite against PostgreSQL (CI does).
    SQLALCHEMY_DATABASE_URI = database_url(os.environ.get("TEST_DATABASE_URL"), "sqlite://")
    SQLALCHEMY_ENGINE_OPTIONS = engine_options(SQLALCHEMY_DATABASE_URI)
    APP_ORIGIN = "http://localhost"
    EXTRA_ORIGINS: list[str] = []
    COOKIE_SECURE = False
    HSTS_ENABLED = False
    RATELIMIT_ENABLED = False
    REGISTRATION_MODE = "open"
    LOCKOUT_BASE_SECONDS = 60


class ProductionConfig(Config):
    ENV_NAME = "production"


CONFIGS = {
    "development": DevelopmentConfig,
    "testing": TestingConfig,
    "production": ProductionConfig,
}


def validate_production(cfg: Config) -> None:
    """Fail fast on dangerous production settings."""
    problems = []
    if len(cfg.SECRET_KEY) < 32:
        problems.append("SECRET_KEY must be set to a random string of at least 32 characters")
    if not cfg.APP_ORIGIN.startswith("https://"):
        problems.append("APP_ORIGIN must be an https:// origin (passkeys and secure cookies need HTTPS)")
    if not cfg.COOKIE_SECURE:
        problems.append("COOKIE_SECURE must be true in production")
    if cfg.REGISTRATION_MODE not in {"first_user", "invite", "open", "closed"}:
        problems.append("REGISTRATION_MODE must be first_user, invite, open or closed")
    if cfg.SPOTIFY_ACCOUNTS_BASE != "https://accounts.spotify.com" or cfg.SPOTIFY_API_BASE != "https://api.spotify.com/v1":
        problems.append("SPOTIFY_ACCOUNTS_BASE / SPOTIFY_API_BASE overrides are for local development only")
    if (cfg.WEATHER_API_BASE != "https://api.open-meteo.com/v1"
            or cfg.GEOCODING_API_BASE != "https://geocoding-api.open-meteo.com/v1"):
        problems.append("WEATHER_API_BASE / GEOCODING_API_BASE overrides are for local development only")
    if cfg.REGISTRATION_MODE == "invite" and len(cfg.INVITE_CODE) < 12:
        problems.append("INVITE_CODE must be at least 12 characters when REGISTRATION_MODE=invite")
    if problems:
        raise RuntimeError("Refusing to start with insecure configuration:\n - " + "\n - ".join(problems))
