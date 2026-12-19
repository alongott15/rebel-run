# Deploying Rebel Run and installing it on your iPhone

Rebel Run needs **HTTPS on a real domain**: iOS only allows passkeys (Face ID), GPS
and home-screen web apps on secure origins. Pick one of the options below: **free** on
Render + Neon, or a small VPS (about €4/month) that never sleeps.

> Passkeys are bound to the domain in `APP_ORIGIN`. If you change domains later,
> sign in with your password and add a new passkey.

---

## Free — Render (app) + Neon (database)

No credit card needed. The catch: Render's free plan puts the app to sleep after 15 minutes
without visitors, and the first request then takes 30–60 seconds while it wakes. The iPhone app
nudges it awake as soon as you open it, and waits patiently when saving a run.

**1. Database (Neon)**
1. Sign up at <https://neon.tech> (GitHub or Google login).
2. Create a project: name `rebel-run`, region **AWS Europe Central (Frankfurt)** (or the one closest to you).
3. On the project dashboard tap **Connect** and copy the connection string. It starts with
   `postgresql://` and ends with `?sslmode=require`. Keep it private: it contains the database password.

**2. App (Render)**
1. Sign up at <https://render.com> with your GitHub account.
2. Open <https://render.com/deploy?repo=https://github.com/alongott15/rebel-run>. Render reads
   [`render.yaml`](../render.yaml) and asks for two values:
   - `DATABASE_URL`: paste the Neon connection string.
   - `INVITE_CODE`: a phrase only you know (12+ characters). You'll type it once when you enlist.
3. Tap **Apply** / **Deploy Blueprint**. The first build takes about 5–10 minutes. Your address is
   shown at the top of the service page, e.g. `https://rebel-run.onrender.com`.
4. Open that address (or enter it in the iPhone app) and **Enlist** with your invite code.
5. Close sign-ups: Render → **rebel-run** → **Environment** → set `REGISTRATION_MODE` to `closed` → **Save**.

Every push to `main` redeploys automatically; database migrations run on start-up.

**If Render stops deploying new versions** (it can lose track of a repository after a rename), let
GitHub tell it instead. CI then deploys `main` only after every check has passed:
1. Render → **rebel-run** → **Settings** → **Deploy Hook** → copy the URL. Treat it like a password:
   anyone who has it can trigger deploys.
2. GitHub → your repository → **Settings** → **Secrets and variables** → **Actions** →
   **New repository secret**. Name: `RENDER_DEPLOY_HOOK_URL`, value: the URL you copied.
3. Optional: Render → **Settings** → **Auto-Deploy** → **Off**, so Render deploys once (from the hook)
   instead of twice.

Without the secret, the "Deploy main to Render" CI step is skipped with a notice. You can always
deploy by hand: Render → **rebel-run** → **Manual Deploy** → **Deploy latest commit**.

Good to know:
- Free Render web services get 750 hours a month, enough for one app running all month.
- Neon's free plan has 0.5 GB of storage, which is years of runs. Download a copy now and then from
  **Settings → Export all data**.
- Spotify: add `https://<your address>/api/spotify/callback` as the redirect URI and set
  `SPOTIFY_CLIENT_ID` in Render's Environment tab.

---

## Fastest — one paste when you create the server (works from your phone)

1. Create an account at a VPS provider (Hetzner Cloud ≈ €4/month, DigitalOcean ≈ $6/month, …)
   and create a server: **Ubuntu 24.04**, the smallest size (1 vCPU, 1–2 GB RAM), any region near you.
   Add your SSH key if the provider asks.
2. In the creation form, open **User data** / **Cloud config** and paste the whole of
   [`deploy/cloud-init.yaml`](../deploy/cloud-init.yaml) (or the self-contained
   [`deploy/cloud-init-standalone.yaml`](../deploy/cloud-init-standalone.yaml), which carries the setup
   script inside it). **Change the invite code** in it to a
   phrase only you know (12+ characters). Optionally put your own domain in `REBELRUN_DOMAIN`.
3. Create the server and note its IPv4 address, e.g. `203.0.113.7`.
4. After 5–8 minutes open **https://203-0-113-7.sslip.io** (your IP with dashes), or your domain.
   That's your Rebel Run address for Safari and for the iPhone app.
5. **Enlist** with the invite code. Then close sign-ups (in the provider's web console or over SSH):
   ```bash
   sed -i 's/^REGISTRATION_MODE=.*/REGISTRATION_MODE=closed/' /opt/rebelrun/.env
   cd /opt/rebelrun && docker compose up -d
   ```

What the setup does ([`deploy/install.sh`](../deploy/install.sh)): installs Docker, a firewall
(SSH/80/443 only), a swap file and automatic security updates; writes `/opt/rebelrun/.env` with a
random `SECRET_KEY` (root-only); builds and starts the app behind Caddy with a Let's Encrypt
certificate; and schedules nightly database backups to `/var/backups/rebelrun` (14 days).
Progress: `/var/log/rebelrun-install.log`. Your invite code is also saved in `/root/rebelrun-invite.txt`.

Sign-ups need the invite code because a new server's address shows up in public certificate logs
within minutes. Without it, whoever found the address first could claim the server.

**Update later:** `sudo bash /opt/rebelrun/deploy/install.sh` (keeps your settings and data).
Already have a server? Run the same command after `git clone`, with
`REBELRUN_INVITE_CODE=…` (and `REBELRUN_DOMAIN=…`) in front of it.

---

## Option A — Small VPS with Docker + automatic HTTPS (manual steps)

Any 1 vCPU / 1 GB Linux server works (Hetzner, DigitalOcean, Linode, Oracle free tier…).
The container runs as UID 10001, so a platform that mounts volumes owned by root needs
the volume made writable for that user.

1. **Point a domain at the server.** Create an `A` (and optionally `AAAA`) DNS record,
   e.g. `rebelrun.yourdomain.com → <server IP>`.
2. **Install Docker** on the server: <https://docs.docker.com/engine/install/>.
3. **Get the code and configure it:**
   ```bash
   git clone https://github.com/alongott15/rebel-run.git rebelrun && cd rebelrun
   cp .env.example .env
   python3 -c "import secrets; print(secrets.token_urlsafe(48))"   # paste as SECRET_KEY
   nano .env    # set REBELRUN_DOMAIN, APP_ORIGIN=https://<same domain>, SECRET_KEY
   ```
4. **Start it:**
   ```bash
   docker compose up -d --build
   docker compose logs -f app     # wait for "Listening at: http://0.0.0.0:8000"
   ```
   Caddy obtains a Let's Encrypt certificate automatically. Ports 80 and 443 must be open.
5. **Firewall:** allow only 22 (SSH), 80 and 443. Use SSH keys and disable password SSH logins.

**Updating:** `git pull && docker compose up -d --build` (migrations run automatically).

**Backups (do this!):** the database lives in the `rebelrun-data` volume.
```bash
# Consistent online snapshot (safe while the app runs), then copy it off the server
docker compose exec app python -c "import sqlite3; s=sqlite3.connect('/data/rebelrun.db'); d=sqlite3.connect('/data/backup.db'); s.backup(d); d.close()"
docker compose exec -T app cat /data/backup.db > rebelrun-backup-$(date +%F).db
```
You can also download everything as JSON from **Settings → Export all data**.

**Locked out?** `docker compose exec app flask --app wsgi unlock-user you@example.com`

---

## Option B — Quick test from your own computer

Run the stack locally and expose it through an HTTPS tunnel, such as
[Tailscale Funnel](https://tailscale.com/kb/1223/funnel) or
[Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/).
Set `APP_ORIGIN` to the tunnel's `https://` URL and run the Docker image with
`TRUSTED_PROXY_COUNT=1`. This is handy for a trial, but your runs only sync while
your computer is on, so use Option A for daily training.

---

## On your iPhone

1. Open your Rebel Run URL in **Safari** (not Chrome; iOS only installs web apps from Safari).
2. Tap **Share** (square with arrow) → **Add to Home Screen** → **Add**.
3. Open **Rebel Run** from the home screen and **Enlist**. The first account becomes the
   owner, and registration then closes automatically (`REGISTRATION_MODE=first_user`).
4. **Face ID:** Settings → *Add Face ID passkey* → confirm your password → approve.
   From now on, tap *Sign in with Face ID*.
5. **Reminders:** Settings → choose your mission time → *Create calendar link* →
   *Add to Calendar* → *Subscribe*. Missions appear in the iOS Calendar with an alert
   15 minutes before. The link is secret; revoke it in Settings if it ever leaks.
6. **Location:** allow location access the first time you launch a run. If you denied it:
   iPhone Settings → Privacy & Security → Location Services → Safari Websites → *While Using*.
7. **During runs:** keep Rebel Run on screen. It keeps the display awake automatically
   (iOS 18.4+). On older iOS, set Auto-Lock to *Never* while running.

### Using an Apple Watch instead
Record the run in the Workout app, export it as GPX (HealthFit, RunGap, or Strava's
website), save it to Files, then open **Log a run → Import GPX** in Rebel Run. The import
matches the day's mission automatically, and importing the same file twice is harmless.

---

## Optional: connect Spotify (mission soundtracks)

Rebel Run can start a playlist in the Spotify app when you ignite a mission, show
what's playing on the run screen, and fire a "power song" mid-run.

1. Go to <https://developer.spotify.com/dashboard> and **Create app** (any name,
   e.g. "Rebel Run"). Tick **Web API**.
2. Add the **Redirect URI** `https://<your domain>/api/spotify/callback` — it must
   match `APP_ORIGIN` exactly.
3. New Spotify apps start in *development mode*: under **User Management**, add the
   email address of your Spotify account.
4. Copy the **Client ID** into `.env` as `SPOTIFY_CLIENT_ID=...` and restart:
   `docker compose up -d`. No client secret is needed (the app uses PKCE).
5. In the app: **Settings → Ship's radio → Connect Spotify**, then pick your
   **mission soundtracks**.

Notes:
- Starting and controlling playback is a **Spotify Premium** feature (Spotify's rule).
  Free accounts can still open each soundtrack in the Spotify app with one tap.
- Music plays in the Spotify app; Rebel Run is the remote. If Spotify says
  "no active device", open the Spotify app once and play any song, then come back.
- Disconnect any time in Settings, and revoke access at <https://www.spotify.com/account/apps/>.

**Developing without a Spotify account:** run the local stand-in
`python backend/tools/mock_spotify.py` and start the API with
`SPOTIFY_CLIENT_ID=dev-client SPOTIFY_ACCOUNTS_BASE=http://127.0.0.1:5055 SPOTIFY_API_BASE=http://127.0.0.1:5055/v1`.
It serves fictional playlists and enforces PKCE; production refuses these overrides.
