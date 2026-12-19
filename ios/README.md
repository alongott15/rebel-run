# Rebel Run for iPhone (native app)

A native SwiftUI app for iOS 17+. It talks to the same Rebel Run server as the web app
(the Flask backend in `../backend`), so your plan, runs, XP and hangar are the same everywhere.

<table>
  <tr>
    <td><img src="../docs/screenshots/ios/12-dashboard.jpg" width="180" alt="Command deck"></td>
    <td><img src="../docs/screenshots/ios/15-launch-bay.jpg" width="180" alt="Launch bay"></td>
    <td><img src="../docs/screenshots/ios/16-live-run.jpg" width="180" alt="Live run"></td>
    <td><img src="../docs/screenshots/ios/17-debrief.jpg" width="180" alt="Debrief"></td>
  </tr>
  <tr>
    <td><img src="../docs/screenshots/ios/14-medbay-scan.jpg" width="180" alt="Med-bay scan"></td>
    <td><img src="../docs/screenshots/ios/21-galaxy-map.jpg" width="180" alt="Galaxy map"></td>
    <td><img src="../docs/screenshots/ios/24-galaxy-badges.jpg" width="180" alt="Badges"></td>
    <td><img src="../docs/screenshots/ios/25-settings.jpg" width="180" alt="Settings"></td>
  </tr>
  <tr>
    <td><img src="../docs/screenshots/ios/27-weight-journey.jpg" width="180" alt="Weight journey"></td>
    <td><img src="../docs/screenshots/ios/28-weight-journey-fuel.jpg" width="180" alt="Fuel plan"></td>
    <td><img src="../docs/screenshots/ios/29-training-bay.jpg" width="180" alt="Training bay"></td>
    <td><img src="../docs/screenshots/ios/31-session-player.jpg" width="180" alt="Guided session"></td>
  </tr>
  <tr>
    <td><img src="../docs/screenshots/ios/36-forge-program.jpg" width="180" alt="The Forge program"></td>
    <td><img src="../docs/screenshots/ios/40-trial-pushups.jpg" width="180" alt="Fitness trial push-up counter"></td>
    <td><img src="../docs/screenshots/ios/43-trial-levels.jpg" width="180" alt="Starting levels after the trial"></td>
    <td><img src="../docs/screenshots/ios/46-forge-session-harder.jpg" width="180" alt="Forge session with easier and harder swaps"></td>
  </tr>
  <tr>
    <td><img src="../docs/screenshots/ios/50-dashboard-run-timing.jpg" width="180" alt="Heat-aware run timing on the dashboard"></td>
    <td><img src="../docs/screenshots/ios/49-run-timing-city.jpg" width="180" alt="Pick your city for run timing"></td>
    <td><img src="../docs/screenshots/ios/47-dashboard-forge.jpg" width="180" alt="Command deck in bodyweight focus"></td>
    <td><img src="../docs/screenshots/ios/48-dashboard-forge-scrolled.jpg" width="180" alt="Command deck, further down"></td>
  </tr>
</table>

All 50 screenshots in [docs/screenshots/ios](../docs/screenshots/ios) are taken by the UI tour on CI
(push a commit with `[screenshots]` in its message to refresh them).

What the native app adds over the web app:

| | Web app (PWA) | iPhone app |
|---|---|---|
| GPS with the screen locked | ✗ (screen must stay on) | ✓ background location |
| Lock Screen & Dynamic Island | ✗ | ✓ Live Activity: time, distance, pace, current interval |
| Home Screen & Lock Screen widgets | ✗ | ✓ today's mission, daily steps and streak |
| Apple Health | GPX import only | ✓ saves runs with route · ✓ saves Forge, strength and mobility sessions and trials as workouts · ✓ imports Apple Watch runs · ✓ body weight · ✓ daily steps · ✓ prefills the med-bay sleep rating |
| No signal | runs, sessions and trials wait in the browser | runs, sessions and trials wait on the iPhone |
| 7-day sideload expiry | – | ✓ warning on the dashboard and reminders a day and 3 hours before |
| Voice crew over music | ✓ | ✓ ducks Spotify instead of pausing it |
| Haptics on interval changes / splits | limited | ✓ |
| Reminders | calendar feed | ✓ local notifications on mission days (+ calendar feed) |
| App lock | ✗ | ✓ Face ID / passcode |
| Passkeys | ✓ | ✓ (needs a paid Apple developer account, see below) |

Everything else is here too: onboarding and plan builder, the opening crawl, story transmissions,
command deck, the weekly mission report, heat-aware run timing, med-bay check-ins, the weight-loss journey (weigh-ins, trend, goal, fuel plan),
the Forge bodyweight-first program (progressive blocks, movement ladders with easier/harder swaps,
monthly fitness trials, daily steps goal), guided bodyweight strength and mobility sessions, missions (move/skip/restore), launch bay, debrief and rewards,
logbook with charts and maps, GPX import/export, galaxy map, crew, hangar, badges, Spotify
mission soundtracks, sessions, security log, data export and account deletion.

---

## 1. Run a Rebel Run server

The app needs your server reachable over **HTTPS** (plain `http://` is only accepted for
`localhost` / `*.local` while developing). Follow [docs/DEPLOY.md](../docs/DEPLOY.md).
On first launch the app asks for the server address, e.g. `rebelrun.example.com`.

## 2. Install the app on your iPhone (free)

All free routes use your normal Apple ID. Apple lets free accounts run self-installed apps for
**7 days** at a time, and up to 3 such apps at once. Your plan, runs and progress live on your
server, so renewing or updating the app loses nothing.

Every build that passes CI on `main` is published as a GitHub Release with `RebelRun.ipa`.
To publish a fresh build by hand, open **Actions → iOS → Run workflow** on `main`.

### Option A — Sideloadly (recommended, works in every country)

1. On your Mac or PC, install [Sideloadly](https://sideloadly.io). If macOS won't open it, go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
2. Download the latest
   [`RebelRun.ipa`](https://github.com/alongott15/rebel-run/releases/latest/download/RebelRun.ipa).
3. Connect the iPhone with a cable that **carries data** (many charging-only cables don't), directly
   to the computer. Unlock it and tap **Trust** on "Trust This Computer?". On a Mac, the iPhone should
   now appear in Finder's sidebar; if it doesn't, Sideloadly can't see it either.
4. In Sideloadly, choose your **iPhone** in the device menu, not the Mac. Macs with Apple chips can
   run iPhone apps, so when no phone is detected Sideloadly quietly installs on the Mac instead.
5. Drag `RebelRun.ipa` in, enter your Apple ID and press **Start**. Keep the iPhone unlocked until
   it says **Done**.
6. On the iPhone: **Settings → General → VPN & Device Management** → your Apple ID → **Trust**.
7. Tap the Rebel Run icon. If iOS says **Developer Mode Required**, tap OK, then turn on
   **Settings → Privacy & Security → Developer Mode** (at the very bottom; the switch only appears
   after you try to open a sideloaded app), tap **Restart**, and choose **Turn On** after the restart.

**Every 7 days**, plug in and press **Start** again with the same or a newer IPA. **Updates** work
the same way with the newest IPA. The app shows when its signature runs out (Settings → This iPhone),
warns on the dashboard in the last two days, and sends a reminder a day and three hours before
(allow notifications when asked).

### Option B — Mac + Xcode (free Apple ID, builds from source)

1. Install **Xcode 16+** from the Mac App Store and XcodeGen: `brew install xcodegen`.
2. In Xcode › **Settings › Accounts**, add your Apple ID; it gets a free **Personal Team**.
3. Edit [`ios/Signing.xcconfig`](Signing.xcconfig): set `REBELRUN_BUNDLE_ID` to something unique
   such as `com.yourname.rebelrun`. Optionally paste your team ID into `DEVELOPMENT_TEAM`.
4. Generate and open the project:
   ```bash
   cd ios
   xcodegen generate
   open RebelRun.xcodeproj
   ```
5. If you left `DEVELOPMENT_TEAM` empty: select the **RebelRun** and **RebelRunWidgets** targets →
   *Signing & Capabilities* → Team: your Personal Team.
6. Connect your iPhone with a cable, turn on **Developer Mode** (Settings › Privacy & Security), pick
   the iPhone as the destination and press ▶︎. The first time, trust your developer certificate in
   *Settings › General › VPN & Device Management*.

After 7 days the app stops opening: plug in and press ▶︎ again. Apple Health works with this route.

### Option C — AltStore or SideStore (automatic refresh, where available)

Each release also carries an **AltStore source**, a feed that lets AltStore/SideStore install Rebel Run
and offer updates. These stores renew the 7-day signature for you, but aren't available everywhere:
**AltStore PAL** is EU-only, and **SideStore** needs a helper VPN app (LocalDevVPN) that isn't in every
country's App Store. If either one is missing for you, use Sideloadly.

1. Install [SideStore](https://sidestore.io) or [AltStore](https://altstore.io) once (this first setup
   needs a Mac or Windows PC).
2. On your iPhone, open AltStore/SideStore → **Sources** → **+** and add:
   ```
   https://github.com/alongott15/rebel-run/releases/latest/download/altstore-source.json
   ```
3. Open **Rebel Run** in that source → **Free** / **Install**, and sign in with your Apple ID when asked.
4. Trust your Apple ID and turn on Developer Mode as in steps 6–7 of option A.

### Notes for every route

- The widgets and Live Activity are an app extension, so the app uses 2 of the free
  account's App IDs (10 per week).
- **Widgets** read today's mission from an App Group shared with the app. Installers that support
  App Groups register it with your Apple ID (sometimes under a slightly different name, which the app
  detects from its provisioning profile). If an installer doesn't, the widget says "This install
  can't share data with widgets" and everything else works. Add it from the Home Screen (long-press → **Edit** → **Add Widget** →
  Rebel Run) or the Lock Screen (long-press → **Customize** → Lock Screen → add widgets).
- Apple Health needs the HealthKit capability. If your install route can't enable it for a free
  account, the app tells you, and everything else keeps working (GPX import still brings in watch
  runs, and steps can be logged by hand).

### Later: TestFlight (paid, no 7-day limit)

With the Apple Developer Program ($99/year) the same project can go to TestFlight:
*Product → Archive → Distribute App → TestFlight*. That also unlocks native passkeys (below).

---

## 3. First launch

1. Enter your server address → **Connect**.
2. **Enlist** (or sign in). The first account on a fresh server becomes yours.
3. Answer BX-42's briefing — the plan is built for you.
4. Allow **Location → While Using the App** when you launch your first run. Tracking keeps going
   with the screen locked (you'll see the blue location pill). The app never tracks outside a run.
5. Optional, in **Settings**: Apple Health (workouts, steps, sleep prefill), run timing (pick your
   city), mission reminders, Face ID lock, Spotify, calendar feed.
6. Weight loss more than race day? **Settings → Training focus → Explore the Forge** makes the
   bodyweight program your main plan, with a few easy runs alongside.

## Passkeys (optional, paid account)

iOS only lets an app use passkeys for a domain that vouches for it:

1. Server: set `APPLE_APP_IDS=<TEAMID>.<bundle id>` (e.g. `ABCDE12345.com.yourname.rebelrun`).
   The server then publishes `/.well-known/apple-app-site-association`.
2. App: add this to `ios/RebelRun/RebelRun.entitlements`, with your server's host:
   ```xml
   <key>com.apple.developer.associated-domains</key>
   <array><string>webcredentials:rebelrun.example.com</string></array>
   ```
3. Rebuild. *Settings → Passkeys → Add a passkey*, then sign in with Face ID.

Passkeys created in Safari for the web app work in the native app too (same domain, iCloud Keychain).
Associated Domains isn't available to free accounts — password sign-in (with iCloud Keychain
autofill) works everywhere.

## Spotify

Works the same as on the web: your server needs `SPOTIFY_CLIENT_ID` (see DEPLOY.md). Connecting
from the app opens a secure Apple sign-in sheet; the server hands it a one-time link and ties the
Spotify callback to that sheet with a short-lived browser cookie, then returns you to the app via
`rebelrun://spotify`. Spotify tokens stay encrypted on the server — never on the phone.
Premium lets the app start and control playback; on Free, playlists open in the Spotify app.

---

## Security notes

- Session and CSRF cookies are kept in the **Keychain** (`AfterFirstUnlockThisDeviceOnly`), never in
  plain files; URLSession's own cookie store and cache are disabled. Cookies are bound to the server
  host and cleared if you switch servers.
- Every state-changing request carries the CSRF token, exactly like the web app; the server's
  session revocation, lockouts and rate limits apply unchanged.
- HTTPS is enforced for any non-local server (App Transport Security + the app's own check).
- The in-progress run checkpoint uses iOS file protection; it is deleted as soon as the run is saved
  or discarded.
- Optional Face ID / passcode lock after 2 minutes in the background (never mid-run).
- Workouts saved without signal wait in a protected file (`completeUntilFirstUserAuthentication`) tied to
  the account that recorded them, and only ever upload to that account. Signing out keeps them until
  the same pilot signs in again.
- The widget snapshot holds only today's mission title, steps, streak and rank; it is deleted when you
  sign out.
- Sleep prefill reads last night's sleep from Apple Health on the phone; only the 1–5 rating you
  submit reaches the server.

## Development

```bash
cd ios && xcodegen generate
# unit tests (model decoding against real API fixtures, intervals, tracker filter, story, cookies,
# weekly report, weather, offline queue, sleep rating, expiry reminders, widget snapshot)
xcodebuild test -project RebelRun.xcodeproj -scheme RebelRun -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

- The **UI tour** (`RebelRunUITests`) drives the whole app — sign-up, onboarding, crawl, a run,
  rewards, galaxy, settings — and saves screenshots. It runs when a server is listening on
  `http://localhost:5000` (`cd backend && flask --app wsgi run --port 5000`) and skips otherwise.
- Regenerate the API fixtures after changing the backend: `cd backend && python tools/export_ios_fixtures.py`.
- `crew.json` (characters and story lines) is exported from `frontend/src/lib/crew.ts` so both apps
  tell the same story.
- CI (`.github/workflows/ios.yml`) builds on macOS, runs both test targets on a simulator against a
  real local server, uploads the screenshots and an unsigned IPA.

```
ios/
  project.yml            XcodeGen project (app, Live Activity extension, unit + UI tests)
  RebelRun/
    App/                 entry point, app state, root navigation, Face ID lock, reminders
    Core/                API client + Keychain cookie jar, models, formatting, intervals, crew & story, geo
    Design/              theme tokens, components (holo panels, blade bars, buttons), starfield, art views
    Features/            Setup, Auth (+passkeys), Onboarding, Story, Dashboard (+med-bay), Missions,
                         Run (tracker, controller, voice crew, live/debrief), Logbook, Galaxy (+hangar),
                         Settings (+soundtracks), Health, Spotify
    Resources/           asset catalog (portraits, planets, droids, ships, icon), fonts (OFL), crew.json
  RebelRunWidgets/       Live Activity for Lock Screen & Dynamic Island
  Shared/                ActivityKit attributes shared by app and widget
  RebelRunTests/         XCTest + JSON fixtures captured from the real API
  RebelRunUITests/       end-to-end UI tour with screenshots
```
