"""Rebel Run — a gamified marathon quest. Flask application factory."""

from __future__ import annotations

import logging
import os
from pathlib import Path

from flask import Flask, abort, jsonify, send_from_directory
from pydantic import ValidationError
from werkzeug.exceptions import HTTPException
from werkzeug.middleware.proxy_fix import ProxyFix

from .config import CONFIGS, validate_production
from .extensions import db, limiter, migrate
from .security.headers import apply_security_headers
from .security.sessions import apply_session_cookies, csrf_protect, ensure_csrf_cookie, load_session

log = logging.getLogger("rebelrun")

ERROR_CODES = {
    400: "bad_request", 401: "unauthorized", 403: "forbidden", 404: "not_found", 405: "method_not_allowed",
    409: "conflict", 413: "too_large", 415: "unsupported_media_type", 429: "rate_limited", 500: "server_error",
}
FRIENDLY = {
    401: "Please sign in to continue.",
    404: "Not found.",
    413: "That upload is too large.",
    429: "Too many requests — take a breather and try again shortly.",
}


def create_app(config_name: str | None = None) -> Flask:
    config_name = config_name or os.environ.get("REBELRUN_ENV", "development")
    cfg = CONFIGS[config_name]()
    if config_name == "production":
        validate_production(cfg)

    app = Flask(__name__, static_folder=None)
    app.config.from_object(cfg)
    app.config["ALLOWED_ORIGINS"] = cfg.allowed_origins

    if app.config["TRUSTED_PROXY_COUNT"]:
        n = app.config["TRUSTED_PROXY_COUNT"]
        app.wsgi_app = ProxyFix(app.wsgi_app, x_for=n, x_proto=n, x_host=n)  # type: ignore[method-assign]

    if app.config["SQLALCHEMY_DATABASE_URI"].startswith("sqlite:///"):
        Path(app.config["SQLALCHEMY_DATABASE_URI"].removeprefix("sqlite:///")).parent.mkdir(parents=True, exist_ok=True)

    db.init_app(app)
    migrate.init_app(app, db, directory=str(Path(__file__).resolve().parent.parent / "migrations"))
    limiter.init_app(app)

    app.before_request(load_session)
    app.before_request(csrf_protect)
    app.before_request(ensure_csrf_cookie)
    app.after_request(apply_session_cookies)
    app.after_request(apply_security_headers)

    _register_errors(app)
    _register_blueprints(app)
    _register_frontend(app)
    _register_cli(app)
    return app


def _register_blueprints(app: Flask) -> None:
    from .api import (
        account,
        auth,
        body,
        calendar,
        forge,
        game,
        hangar,
        passkeys,
        plan,
        recovery,
        report,
        runs,
        sessions,
        spotify,
        steps,
        weather,
    )

    for mod in (auth, passkeys, account, plan, runs, game, calendar, hangar, recovery, spotify, body, sessions, forge, steps,
                report, weather):
        app.register_blueprint(mod.bp)

    @app.get("/api/health")
    def health():
        return jsonify({"status": "ok"})

    @app.get("/.well-known/apple-app-site-association")
    def apple_app_site_association():
        """Lets the native iOS app use this domain's passkeys (webcredentials)."""
        import re

        apps = [a for a in app.config.get("APPLE_APP_IDS", []) if re.fullmatch(r"[A-Z0-9]{10}\.[A-Za-z0-9.-]{1,120}", a)]
        if not apps:
            abort(404)
        resp = jsonify({"webcredentials": {"apps": apps}})
        resp.headers["Cache-Control"] = "public, max-age=3600"
        return resp


def _register_errors(app: Flask) -> None:
    from .api.common import ApiError, error_response

    @app.errorhandler(ApiError)
    def _api_error(exc: ApiError):
        resp = error_response(exc.status, exc.code, exc.message, **exc.extra)
        if exc.status == 429 and "retry_after" in exc.extra:
            resp.headers["Retry-After"] = str(exc.extra["retry_after"])
        return resp

    @app.errorhandler(HTTPException)
    def _http_error(exc: HTTPException):
        code = exc.code or 500
        message = exc.description if code not in FRIENDLY or code == 403 else FRIENDLY[code]
        if code == 400 and exc.description and "browser (or proxy) sent a request" in exc.description:
            message = "Malformed request."
        resp = error_response(code, ERROR_CODES.get(code, "error"), message)
        if code == 429:
            resp.headers["Retry-After"] = "60"
        return resp

    @app.errorhandler(ValidationError)
    def _validation(exc: ValidationError):
        return error_response(400, "validation_error", "Invalid input.")

    @app.errorhandler(Exception)
    def _unhandled(exc: Exception):  # pragma: no cover - safety net
        log.exception("Unhandled error")
        db.session.rollback()
        return error_response(500, "server_error", "Something went wrong on our side. Your data is safe — try again.")


def _register_frontend(app: Flask) -> None:
    dist: Path = Path(app.config["FRONTEND_DIST"]).resolve()
    no_cache = {"sw.js", "registerSW.js", "manifest.webmanifest", "index.html"}

    @app.get("/", defaults={"path": ""})
    @app.get("/<path:path>")
    def frontend(path: str):
        if path.startswith(("api/", "cal/")):
            abort(404)
        index = dist / "index.html"
        if not index.is_file():
            return jsonify({"message": "Frontend not built. Run `npm run build` in frontend/."}), 404
        candidate = (dist / path).resolve() if path else index
        if path and candidate.is_file() and dist in candidate.parents:
            resp = send_from_directory(dist, path)
            if path.startswith("assets/"):
                resp.headers["Cache-Control"] = "public, max-age=31536000, immutable"
            elif path in no_cache:
                resp.headers["Cache-Control"] = "no-cache"
            else:
                resp.headers["Cache-Control"] = "public, max-age=86400"
            return resp
        if "." in path.rsplit("/", 1)[-1]:
            abort(404)  # missing static file: don't serve the SPA shell for it
        resp = send_from_directory(dist, "index.html")
        resp.headers["Cache-Control"] = "no-cache"
        return resp


def _register_cli(app: Flask) -> None:
    import click

    @app.cli.command("create-db")
    def create_db():
        """Create tables directly (dev convenience; production uses `flask db upgrade`)."""
        db.create_all()
        click.echo("Database tables created.")

    @app.cli.command("unlock-user")
    @click.argument("email")
    def unlock_user(email: str):
        """Clear a login lockout."""
        from .models import User

        user = db.session.scalar(db.select(User).filter_by(email=email.strip().lower()))
        if user is None:
            raise click.ClickException("No such user.")
        user.failed_login_count = 0
        user.locked_until = None
        db.session.commit()
        click.echo("Unlocked.")
