# Security design

Rebel Run stores health-adjacent personal data (GPS routes reveal where you live and
when you're out), so it is built defensively even though it is a personal app.

## Threat model

| Threat | Controls |
|---|---|
| Credential stuffing / brute force | Argon2id hashes; 10/min & 60/h per-IP login limits; per-account exponential lockout (5 fails → 1 min, doubling to 1 h); passkeys as a phishing-proof alternative |
| User enumeration | Same error for unknown email and wrong password; a dummy Argon2 verification equalises timing |
| Session theft via XSS | Session token only in an `httpOnly` cookie (never readable by JS); strict CSP (`script-src 'self'`, no inline scripts, no third-party origins); React escaping |
| Session fixation / replay | New random 256-bit token on every login; only its SHA-256 hash is stored; idle (14 d) and absolute (60 d) expiry; server-side revocation (logout, "sign out others", password change) |
| CSRF / login CSRF | `SameSite=Lax` session cookie; double-submit CSRF token (`SameSite=Strict` cookie + `X-CSRF-Token` header) that must match the token bound to the server-side session; cross-site `Origin`/`Sec-Fetch-Site` rejected; JSON-only bodies |
| Phishing | WebAuthn passkeys are origin-bound; user verification (Face ID) required; challenges are single-use, expire in 5 min and are bound to an `httpOnly` cookie; sign counters checked |
| Broken object-level authorization (IDOR) | All resources keyed by random UUIDs *and* filtered by `user_id`; tests verify one user can't read, edit, delete or link another's data |
| Injection | SQLAlchemy ORM only (parameterised); Pydantic validation with `extra="forbid"`, bounds on every number and string |
| XML attacks via GPX | `defusedxml` forbids DTDs/entities/external refs (XXE, billion laughs); 5 MB / 100k-point caps; tests included |
| Path traversal | Static files are served via `send_from_directory` (safe join) with an explicit containment check; tested |
| Clickjacking / embedding | `frame-ancestors 'none'`, `X-Frame-Options: DENY`, COOP/CORP same-origin |
| Downgrade / sniffing | HSTS (2 years), `upgrade-insecure-requests`, `__Host-` + `Secure` cookies, Caddy-managed TLS |
| Data leakage to third parties | No analytics, no CDNs, self-hosted fonts, route maps drawn locally (no tile servers), `Referrer-Policy: no-referrer`, `Cache-Control: no-store` on the API |
| Strangers signing up on your server | `REGISTRATION_MODE=first_user`: sign-ups close after the owner enlists (or use an invite code) |
| Third-party (Spotify) account takeover via OAuth | Authorization code + PKCE (S256); `state` is 256-bit random, stored hashed, single-use, 10-minute TTL and bound to the signed-in user; redirect URI fixed to `APP_ORIGIN`; connect requires CSRF token |
| Spotify token theft | Tokens encrypted at rest (Fernet, key derived from `SECRET_KEY` via HKDF), refreshed server-side, never sent to the browser; all Spotify calls proxied; minimal scopes (no email, no payment data); export never includes tokens |
| Content injection via music metadata | Spotify URIs validated (`spotify:(playlist|album|track):id`); artwork only from Spotify image CDNs (CSP `img-src`), no script or connect allowances |
| Body data exposure (weight, height, birth year) | Off until you opt in; owner-scoped like every other record (IDOR tests); never in the calendar feed; goals validated against a healthy-weight floor and a safe weekly pace; Apple Health sync is opt-in, reads only body weight and skips the app's own samples; included in export and deleted with the account |
| Fitness data exposure (steps, trial results, movement levels) | Owner-scoped (IDOR tests); every value range-checked by strict schemas (steps per day capped, no future days, a 60-day backfill window); Apple Health step sync is opt-in and read-only; imports and trials are idempotent; never in the calendar feed; included in export and deleted with the account |
| Location leakage via weather lookups | Run timing uses a city you type, never GPS; only the city name and its coordinates rounded to 2 decimals (about 1 km) are stored, and only those coordinates are sent to Open-Meteo (HTTPS, keyless, fixed hosts that production can't override, 6 s timeout, generic User-Agent, nothing about you). Lookups go through your server, so the browser and app never contact the weather service; forecasts are cached for 30 minutes; search and forecast endpoints are rate-limited; turning run timing off deletes the stored city |
| Sleep data exposure | Sleep prefill (iPhone) is opt-in and reads last night's sleep from Apple Health on the device; only the 1–5 rating you submit in the med-bay scan reaches the server |
| Offline queue and widget data on the phone | Workouts saved without signal sit in a file-protected store tagged with the pilot who recorded them and only upload to that account (idempotent by `client_id`); the widget snapshot holds today's mission title, steps, streak and rank only and is deleted on sign-out |
| Calendar feed leakage | 256-bit random token in the URL, only its hash stored; rotate or revoke anytime; read-only and rate-limited |
| Misconfiguration | Production refuses to boot with a short `SECRET_KEY`, a non-HTTPS origin or insecure cookies |
| Container breakout impact | Non-root user, read-only root FS, all Linux capabilities dropped, `no-new-privileges` |
| Vulnerable dependencies | Pinned versions; CI runs `pip-audit`, `npm audit`, `bandit`; Dependabot weekly |

## Accountability

- **Security log** (Settings): sign-ins, failures, lockouts, passkey and password changes, exports.
- **Sessions** (Settings): device, IP and last activity, with one-tap revocation.
- **Data rights:** full JSON export and permanent account deletion (password-confirmed).

## Operational checklist

- [ ] `SECRET_KEY` is a fresh 48-character random value, stored only in `.env` (never committed).
- [ ] `APP_ORIGIN` is your exact `https://` domain.
- [ ] Optional: `WEATHER_ENABLED=false` turns off run timing (no requests to Open-Meteo at all).
- [ ] The Render deploy hook URL lives only in the `RENDER_DEPLOY_HOOK_URL` GitHub secret (anyone with it can trigger a deploy).
- [ ] Server firewall allows only 22, 80 and 443; SSH uses keys only.
- [ ] Backups of the `rebelrun-data` volume are scheduled and tested.
- [ ] A Face ID passkey is added and the password is a unique passphrase (use iCloud Keychain).
- [ ] Dependabot PRs and CI results are reviewed and merged regularly.
