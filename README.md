# REBEL RUN — a marathon quest across the galaxy

**Rebel Run** is a personal, gamified marathon-training app for iPhone — a **native
SwiftUI app** (with background GPS, Live Activities and Apple Health) plus a web app
that works anywhere, both backed by your own secure server. It turns a
6–8 month build-up into a space-opera campaign. The galaxy is ruled by the
*Dominion of Stillness*, which jams every transmission, so the Rebellion carries
its messages on foot — and you are its newest courier. Every run is a mission,
every long run is a boss fight, and every training phase is a planet to liberate
on the way to Aurelia Prime, where your marathon awaits.

It is built for a runner **coming back after years away**: the plan starts with
run/walk intervals, grows gently, protects you from doing too much too soon, and
rewards consistency rather than heroics.

**Native iPhone app** (SwiftUI — screenshots captured automatically by the UI tour on CI):

<table>
  <tr>
    <td><img src="docs/screenshots/ios/12-dashboard.jpg" width="200" alt="Native command deck"></td>
    <td><img src="docs/screenshots/ios/10-transmission-intro.jpg" width="200" alt="Story transmission"></td>
    <td><img src="docs/screenshots/ios/16-live-run.jpg" width="200" alt="Live run with background GPS"></td>
    <td><img src="docs/screenshots/ios/18-reward.jpg" width="200" alt="Rewards after a run"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/ios/07-onboarding-briefing.jpg" width="200" alt="Your route through the galaxy"></td>
    <td><img src="docs/screenshots/ios/09-crawl.jpg" width="200" alt="Opening crawl"></td>
    <td><img src="docs/screenshots/ios/23-galaxy-hangar.jpg" width="200" alt="Hangar"></td>
    <td><img src="docs/screenshots/ios/22-galaxy-crew.jpg" width="200" alt="Crew roster"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/ios/34-forge-pitch.jpg" width="200" alt="The Forge: bodyweight first"></td>
    <td><img src="docs/screenshots/ios/36-forge-program.jpg" width="200" alt="Forge program with block and trial"></td>
    <td><img src="docs/screenshots/ios/41-trial-squats.jpg" width="200" alt="Fitness trial squat minute"></td>
    <td><img src="docs/screenshots/ios/45-forge-session-player.jpg" width="200" alt="Guided Forge session"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/ios/50-dashboard-run-timing.jpg" width="200" alt="Heat-aware run timing on the dashboard"></td>
    <td><img src="docs/screenshots/ios/49-run-timing-city.jpg" width="200" alt="Pick your city for run timing"></td>
    <td><img src="docs/screenshots/ios/47-dashboard-forge.jpg" width="200" alt="Command deck in bodyweight focus"></td>
    <td><img src="docs/screenshots/ios/38-forge-trials-steps.jpg" width="200" alt="Fitness trials and daily steps"></td>
  </tr>
</table>

**Web app** (installable PWA):

<table>
  <tr>
    <td><img src="docs/screenshots/dashboard.jpg" width="200" alt="Command deck with today's mission"></td>
    <td><img src="docs/screenshots/transmission.jpg" width="200" alt="Story transmission from a rebel ally"></td>
    <td><img src="docs/screenshots/running.jpg" width="200" alt="Live run tracker with interval coaching"></td>
    <td><img src="docs/screenshots/reward.jpg" width="200" alt="XP, credits and achievements after a run"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/hangar.jpg" width="200" alt="Hangar with your upgradable starship"></td>
    <td><img src="docs/screenshots/crew.jpg" width="200" alt="Crew roster of allies and bosses"></td>
    <td><img src="docs/screenshots/boss.jpg" width="200" alt="Boss encounter on a long-run mission"></td>
    <td><img src="docs/screenshots/medbay.jpg" width="200" alt="Med-bay recovery check-in"></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/soundtracks.jpg" width="200" alt="Spotify mission soundtracks"></td>
    <td><img src="docs/screenshots/music-run.jpg" width="200" alt="Run screen with Spotify now playing and power song"></td>
    <td><img src="docs/screenshots/welcome.jpg" width="200" alt="Sign-up screen"></td>
    <td><img src="docs/screenshots/crawl.jpg" width="200" alt="Opening crawl"></td>
  </tr>
</table>

> **Health first.** Rebel Run is not medical advice. After a long break from running,
> check in with a doctor before starting, and treat pain that changes how you run as
> a reason to stop and get it looked at — the app will happily let you skip or move missions.

---

## What's inside

### Training that fits a returning runner
- **Adaptive marathon plan** generated from your starting point (from "starting from zero" to "running regularly"), race date, available days and long-run day.
- **Foundation → Base → Build → Peak → Taper → Race.** Run/walk first, long runs grow by at most ~15% (≤ 3 km) a week, every 4th week is a cutback, and the last three weeks taper.
- Long runs are **time-capped (~3h15)** using your 5K time, so a slower runner isn't out for 4+ hours.
- Optional **pace zones** and a marathon projection from a recent 5K.
- **Strength sessions** ("Droid Maintenance") on rest days for injury prevention, with a **guided bodyweight player** (no equipment) that calls each move.
- Move, skip or recalibrate missions when life happens — logged runs and XP are kept.

### The game
- **Ranks** from Cadet to Grandmaster — plus *Legend of the Long Run* when you finish.
- **XP** for kilometres and completed missions, **weekly sector bonuses**, and **hyperlane streaks** (weeks in a row hitting ≥ 80% of missions — rest days never break a streak).
- **46 achievements** (First Steps, Dawn Patrol, Comeback Pilot, Half the Galaxy, Through the Wall, Med-Bay Regular, Reinforced Hull, Stronger Than Last Month, Million-Step March, planet liberations…).
- **BX-42**, your coaching droid, with context-aware messages.
- **Reactor heat**: an acute:chronic workload gauge that warns when this week is far above your 4-week average.
- **Anti-overtraining by design:** XP per km is capped at 125% of the planned distance, so running further than planned earns nothing extra.
- Pick your **blade colour** (cyan, emerald, violet, amber, crimson), and it themes the whole UI. An opening crawl starts your campaign.

### Characters along the way
- **15 original characters**, each with a holo-portrait, bio and their own voice: Commander Vela Tor, BX-42, Quartermaster Juno Pell (who runs the galley and your fuel plan), Forgemaster Brakka Vey (who runs the bodyweight program), a **rebel ally** who coaches you through each planet's training phase (Sabo Renn, Kiri Vos, Ranger Tamsin Oak, Dax Ember, Baroness Seraphine Aerin) and a **Dominion boss** guarding its long runs (Sandlord Grusk, Frost Marshal Ysolde, Warden-9, Admiral Vorrhal, the Tempest Engine) — all the way to **Regent Vane** and his Wall at kilometre 32.
- **Story transmissions** when you arrive on a planet, liberate it, and finish the marathon, with intercepted Dominion replies.
- **Boss encounters** on long-run missions, and a "boss defeated" moment when you complete one.
- **Crew roster** that fills in as you reach new planets; allies deliver your daily tip.

### In-run voice crew
- Your planet's ally briefs you at the start and cheers at kilometre marks; BX-42 adds commentary.
- On long runs the boss introduces themselves, taunts you at 25/50/75% of the distance and concedes when you reach the target.
- Each character has a distinct voice (iPhone system voice + pitch/rate); interval cues always take priority. Toggle in the launch bay.

### Hangar & unlockables
- Earn **credits** as you train (1 per 4 XP) and spend them on **starship hulls, engines and paint**, **BX-42 skins**, and **rare blade crystals** that re-theme the app; **titles** unlock free with big achievements.
- Some items need a rank or a liberated planet; prices, requirements and ownership are enforced by the server.
- Your ship flies on the galaxy map.

### Ship's radio (Spotify)
- **Connect Spotify** once (OAuth with PKCE) and pick a playlist per mission type: patrol runs, boss fights, quality missions and race day — plus a **power song**.
- Igniting a mission **starts the right soundtrack** in the Spotify app; the run screen shows **what's playing** (album art, progress) with previous / pause / next and a ⚡ power-song button.
- Tokens are encrypted on your server and never reach the browser. Playback control needs **Spotify Premium**; free accounts get one-tap "Open in Spotify".
- Setup: [docs/DEPLOY.md → Spotify](docs/DEPLOY.md#optional-connect-spotify-mission-soundtracks).

### Recovery check-in (med-bay)
- A 30-second daily scan: sleep, soreness, energy and pain → a **readiness score** with a 7-day trend.
- Conservative advice: low readiness on a hard day suggests downgrading, **pain always means rest**, and pain on 3 of 5 scans recommends seeing a physio or doctor. One tap skips or moves today's mission.

### Weight-loss journey (optional)
Losing weight and training for a marathon pull against each other, so this is built to protect the training:
- **Weigh-ins and a smoothed trend** (an exponential moving average) that ignores day-to-day water swings; the weekly rate comes from a regression over the last three weeks.
- **Safe goals only:** at most 0.75 kg (or 1% of body weight) a week, never below a healthy weight for your height (BMI 18.5), and a warning that pauses the deficit if you lose faster than 1% a week.
- **A daily fuel plan tied to the training plan** from Quartermaster Juno Pell: calories (Mifflin-St Jeor plus that day's training), protein and carbs. A small deficit applies only on easy, strength and rest days. Long runs, the day before them, hard sessions, peak and taper weeks, race week and med-bay red days are fully fuelled.
- **Habit rewards, never kilos:** XP for weigh-ins (capped at 3 a week), strength and mobility sessions, and fuelled boss fights, plus badges like *Ship's Ledger* (4 weeks of weigh-ins) and *Steady Descent* (4 weeks at a safe pace; too fast doesn't count).
- **Training bay:** two full bodyweight strength routines in 3 levels, a short core & hips routine, and three mobility flows (post-run cool-down, rest-day reset, Nimbara flow), each with a guided timer and spoken cues. Strength missions complete when you finish one.
- **Your choice of display:** numbers, or "trend only" to hide kilograms everywhere.
- **Apple Health** (iPhone app): reads body weight from smart scales and writes the weigh-ins you log.
- Private like everything else: never in the calendar feed, included in data export and account deletion. Not medical advice.

### The Forge: bodyweight first (optional)
For when the goal is weight loss and all-round fitness more than race day. One switch in **Settings → Training focus** makes a full bodyweight program the main plan, run by a new ally, **Forgemaster Brakka Vey**:
- **Bodyweight leads, running steps back.** 2–5 strength sessions a week (20, 30 or 40 minutes, no equipment), plus 0–3 easy runs, with at least one full rest day. The marathon plan pauses; past runs, XP and planets stay. Switch back while at least 8 weeks remain before race day, or pick a new race.
- **Progressive in 4-week blocks.** Rounds of timed work get longer and rests shorter each week (35/25 s → 40/20 → 45/15), then week 4 eases off (30/30, one round fewer) and ends with a trial.
- **Eight movement ladders** (squat, lunge, hinge, push, pull, core, side, calf), six rungs each, from wall push-ups to full push-ups and beyond. Every move in a session can go **easier or harder** mid-set, and the choice sticks for next time.
- **Low-impact by default.** Jumping moves only exist at the top rung of a ladder, and only if you turn them on; otherwise level 6 has a quiet version too.
- **Monthly fitness trial:** max push-ups (wall, incline, knee or full), squats in 60 seconds, a plank hold and an optional 3-minute step test to a 96 bpm metronome followed by a 15-second pulse count. The first trial sets your levels; later ones move each ladder at most one rung.
- **Daily steps goal** that starts just above what you already walk and reviews itself weekly: +500 after five goal days, −500 after a rough week (4,000–12,000), or set your own. Streaks and 5 XP per goal day (five a week). The iPhone app syncs steps from **Apple Health**; the web app logs them by hand.

### Weekly mission report
- Every **Sunday from 17:00** a transmission from your crew sums up the week: sector score, runs and kilometres against the plan, Forge sessions, trials, steps, weigh-in trend, med-bay readiness, XP and new insignia, plus a look at next week's key mission.
- A card on the dashboard flags a new report; older weeks are one tap away (back to the week you enlisted).

### Heat-aware run timing
- Pick your **city** (never GPS) and the dashboard suggests the **coolest window** for today's or tomorrow's run, sized to the mission, with an hour-by-hour feels-like strip and tips for heat, UV, humidity and running in the dark.
- Free weather data from **[Open-Meteo](https://open-meteo.com/)**, no API key. Only the city's coordinates, rounded to about 1 km, are stored and sent; forecasts are cached for 30 minutes.

### Running
- **Live GPS tracker:** accuracy, jitter and spike filtering; pause-aware segments; rolling and average pace.
- **Interval coaching:** run/walk and workout timelines with voice cues and 3-2-1 beeps.
- **Screen wake lock**, plus **crash-safe checkpoints**: if iOS reloads the app mid-run, you can resume.
- **Manual logging** and **GPX import** (Apple Watch via HealthFit/RunGap, Strava, Garmin…) with route, splits, elevation and heart rate.
- **Offline outbox:** runs, guided sessions and fitness trials recorded without signal are kept on the device and sync automatically later (idempotent).
- **Holo route maps** drawn locally. There are no third-party map tiles, so your location never leaves your server.
- **iPhone Calendar subscription** for native mission reminders.

### Security & privacy (see [docs/SECURITY.md](docs/SECURITY.md))
- **Face ID passkeys (WebAuthn)** and Argon2id passwords with a NIST-style policy.
- **Server-side sessions** in `httpOnly`, `Secure`, `SameSite`, `__Host-` cookies — no tokens in JavaScript.
- **CSRF protection:** a double-submit token bound to the session, plus Origin/Sec-Fetch-Site checks.
- **Strict CSP** (no inline scripts, no third-party origins), HSTS, frame-ancestors none.
- **Login protection:** per-IP rate limits, per-account exponential lockout, timing-safe responses.
- **Data isolation:** every query is scoped to your account (IDOR tests included). GPX is parsed with `defusedxml` (XXE/billion-laughs tests included).
- **Registration closes after the first account** by default — it's *your* base.
- **Audit:** a security log, session list with remote sign-out, data export and account deletion.
- **Third-party tokens:** Spotify tokens are encrypted at rest and only used server-side.
- **Supply chain:** CI runs ruff, bandit, pip-audit, npm audit, tests and a Docker build; Dependabot keeps dependencies fresh.

---

## Put it on your iPhone

Rebel Run runs on a server you control (passkeys, GPS and secure cookies need **HTTPS**):
free on **Render + Neon**, or a small VPS with a one-paste setup.
👉 Step-by-step server guide: **[docs/DEPLOY.md](docs/DEPLOY.md)**. Then choose:

### Native iPhone app (recommended)

Tracks with the screen locked, shows your run on the Lock Screen and Dynamic Island,
saves runs to Apple Health and imports Apple Watch runs.
👉 **[ios/README.md](ios/README.md)**. It's free with your Apple ID: download
[`RebelRun.ipa`](https://github.com/alongott15/rebel-run/releases/latest/download/RebelRun.ipa) and install it
with [Sideloadly](https://sideloadly.io) from a Mac or PC (works in every country), use the AltStore/SideStore
source for automatic refreshes where those apps are available, or build it from Xcode on a Mac.
TestFlight works too ($99/year).

### Web app (no install)

1. Open your Rebel Run URL in **Safari** → tap **Share** → **Add to Home Screen**.
2. Launch it from the home screen and **enlist** (the first account becomes yours; sign-ups then close).
3. **Settings → Add Face ID passkey** for one-tap sign-in.
4. **Settings → Create calendar link → Add to Calendar** for mission reminders.
5. Allow **Location** when you first launch a run.

Both apps share the same account, plan, logbook and hangar.

---

## Local development

Requirements: Python 3.12+ and Node 22+.

```bash
# Backend (http://localhost:5000)
cd backend
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
flask --app wsgi db upgrade
flask --app wsgi run --port 5000

# Frontend (http://localhost:5173, proxies /api to the backend)
cd frontend
npm install
npm run dev
```

Open http://localhost:5173 and enlist. In development, cookies aren't `Secure` and
passkeys work on `localhost`.

### Tests & checks

```bash
cd backend && pytest && ruff check rebelrun tests && bandit -q -r rebelrun -c pyproject.toml && pip-audit -r requirements.txt
cd frontend && npm run typecheck && npm test && npm audit && npm run build
cd ios && xcodegen generate && xcodebuild test -scheme RebelRun -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

The backend suite (115 tests) covers auth flows, lockout, CSRF/Origin checks, security
headers, cookie flags, IDOR, plan safety rules, the game engine, hangar purchase rules,
recovery advice, the Spotify OAuth/PKCE flow and proxy, GPX attacks, the calendar feed, and full passkey registration/login
with a software authenticator. Frontend tests cover intervals, formatting, geometry
and story progression. The iOS suite decodes JSON captured from the real API, checks the
GPS filter, intervals, story order and the Keychain cookie jar, and a UI test tours the
whole native app against a live local server on CI.

---

## Architecture

```
iPhone app (SwiftUI) or PWA                Your server (Docker)
┌──────────────────────────┐   HTTPS   ┌──────────┐    ┌─────────────────────────────┐
│ React 19 + TS (Vite)     │ ────────▶ │  Caddy   │──▶ │ Flask API (gunicorn)        │
│ • GPS tracker, intervals │           │ TLS/HSTS │    │ • sessions, CSRF, passkeys  │
│ • offline outbox (IDB)   │ ◀──────── │          │ ◀──│ • plan generator            │
│ • service worker         │  cookies  └──────────┘    │ • game engine (pure fn)     │
└──────────────────────────┘                           │ • serves the built PWA      │
                                                       └──────────────┬──────────────┘
                                                                      │ SQLAlchemy
                                                                 SQLite (or Postgres)
```

```
backend/
  rebelrun/
    api/            auth, passkeys, account, plan, runs, game, hangar, recovery, spotify, calendar endpoints
    security/       passwords (Argon2id), sessions + CSRF, headers, audit log
    services/       plan_generator, gamification, hangar, recovery, spotify, lore, geo, gpx, ics
    models.py       SQLAlchemy models (UUID keys, user-scoped)
    schemas.py      Pydantic request validation (extra fields forbidden)
  migrations/       Alembic
  tests/            pytest suite
frontend/
  src/pages/        Welcome, Onboarding, Dashboard, Missions, RunTracker, LogRun, Logbook, Galaxy, Settings
  src/components/   design system: holo panels, blade bars, droid, portraits, ships, planets, emblems, charts, cinematics
  src/lib/          API client, tracker, intervals, crew & story, audio voices, wake lock, offline queue
ios/                native SwiftUI app (XcodeGen project, widgets + Live Activity, unit + UI tests) — see ios/README.md
deploy/             Caddyfile for automatic HTTPS
```

### Configuration

| Variable | Default | Purpose |
|---|---|---|
| `SECRET_KEY` | — (required in prod) | 32+ random characters |
| `APP_ORIGIN` | `http://localhost:5173` | Public `https://` origin; passkeys are bound to it |
| `REGISTRATION_MODE` | `first_user` | `first_user`, `invite` (+`INVITE_CODE`), `open`, `closed` |
| `DATABASE_URL` | SQLite in `backend/instance/` | Or PostgreSQL: `postgresql://…` / `postgres://…` (e.g. Neon) |
| `TRUSTED_PROXY_COUNT` | `0` | Number of reverse proxies to trust for client IPs (`1` behind Caddy) |
| `SESSION_IDLE_DAYS` / `SESSION_MAX_DAYS` | `14` / `60` | Session lifetimes |
| `LOCKOUT_THRESHOLD` | `5` | Failed logins before exponential lockout |
| `RATELIMIT_STORAGE_URI` | `memory://` | Use `redis://…` if you run several workers |
| `WEATHER_ENABLED` | `true` | Heat-aware run timing via Open-Meteo (free, no key); `false` turns it off |
| `SPOTIFY_CLIENT_ID` | — | Optional: enables mission soundtracks (see docs/DEPLOY.md) |
| `APPLE_APP_IDS` | — | Optional: `TEAMID.bundle.id` list so the iPhone app can use passkeys (see ios/README.md) |

Production refuses to start with a weak secret, a non-HTTPS origin or insecure cookies.

---

## Known limits (honest notes)

- **Web app on iPhone:** iOS pauses web apps when the screen locks, so the PWA keeps the screen awake during runs. The **native app** has no such limit (background location, Live Activity).
- **Apple Health** is native-app only (runs, workouts, steps, sleep and body weight); the web app uses GPX import as the bridge for runs.
- **Widgets** need the installer to grant an App Group (shared storage between the app and its widget). Whether a free-account install gets one depends on the tool; if it doesn't, the widget shows a short note instead of your mission and the app works as normal.
- **Free Render servers sleep** after about 15 idle minutes. The first request then takes up to a minute; both apps show a "waking the server" notice meanwhile.
- **The fuel plan is an estimate.** Energy needs vary by person; adjust by how training feels, and check with a doctor before combining a calorie deficit with marathon training.
- **Passkeys in the native app** need a paid Apple Developer account (Associated Domains); password sign-in works with a free account.
- **Sideloaded builds** signed with a free Apple ID expire every 7 days (re-install with Sideloadly, re-run from Xcode or let AltStore refresh). The iPhone app reminds you a day and three hours before.
- **Push notifications** aren't implemented; the native app schedules local mission reminders and both apps offer a private calendar feed.

---

*Rebel Run is an original, fan-inspired project. All names, characters, planets and artwork
in the app are original; it is not affiliated with or endorsed by Lucasfilm or Disney.*
