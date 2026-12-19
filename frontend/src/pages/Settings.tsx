import { useEffect, useState } from "react";
import { Link, useLocation, useSearchParams } from "react-router";
import { RadioSettings } from "../components/Music";
import { useSpotifyStatus } from "../lib/spotify";
import { useBody, useSaveBodySettings } from "../lib/body";
import { useQueryClient } from "@tanstack/react-query";
import { startRegistration } from "@simplewebauthn/browser";
import { useAuth, useUser } from "../auth/AuthContext";
import { api, errorMessage } from "../lib/api";
import { keys, useHangar, usePasskeys, useSecurityLog, useSessions, useUpdateProfile } from "../lib/queries";
import { outbox } from "../lib/offline";
import { passkeysSupported } from "../lib/platform";
import type { BladeColor } from "../lib/types";
import { Icon } from "../components/Icon";
import { Field, Modal, PageTitle, Segmented, useToast } from "../components/ui";
import { CityPicker } from "../components/Weather";

const BLADES: BladeColor[] = ["cyan", "emerald", "violet", "amber", "crimson", "solar", "nebula", "frost"];

function when(iso: string | null): string {
  if (!iso) return "never";
  return new Date(iso).toLocaleString(undefined, { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
}

function deviceName(ua: string | null): string {
  if (!ua) return "Unknown device";
  if (/iPhone/.test(ua)) return "iPhone";
  if (/iPad/.test(ua)) return "iPad";
  if (/Android/.test(ua)) return "Android";
  if (/Macintosh/.test(ua)) return "Mac";
  if (/Windows/.test(ua)) return "Windows PC";
  if (/Linux/.test(ua)) return "Linux";
  return "Browser";
}

const EVENT_LABEL: Record<string, string> = {
  register: "Account created", login: "Signed in", logout: "Signed out", login_failed: "Failed sign-in",
  login_locked: "Sign-in blocked (locked)", password_changed: "Password changed", password_change_failed: "Wrong password on change",
  passkey_added: "Passkey added", passkey_removed: "Passkey removed", passkey_add_failed: "Passkey setup failed",
  passkey_add_denied: "Passkey setup denied", passkey_login_failed: "Failed passkey sign-in", session_revoked: "Session revoked",
  sessions_revoked: "Other sessions revoked", data_exported: "Data exported", calendar_token_created: "Calendar link created",
  calendar_token_revoked: "Calendar link revoked", account_delete_denied: "Account deletion denied",
  spotify_connected: "Spotify connected", spotify_disconnected: "Spotify disconnected", spotify_connect_failed: "Spotify connection failed",
  hangar_purchase: "Hangar purchase",
};

export function Settings() {
  const user = useUser();
  const { logout, setUser } = useAuth();
  const toast = useToast();
  const qc = useQueryClient();
  const update = useUpdateProfile();
  const p = user.profile;
  const passkeys = usePasskeys();
  const spotify = useSpotifyStatus();
  const [params, setParams] = useSearchParams();
  useEffect(() => {
    const result = params.get("spotify");
    if (!result) return;
    const msg = { connected: "Spotify connected — now pick your mission soundtracks.", denied: "Spotify connection cancelled.",
      error: "Couldn't connect Spotify. Please try again." }[result];
    if (msg) toast(msg, result === "connected" ? "info" : "error");
    if (result === "connected") void qc.invalidateQueries({ queryKey: ["spotify"] });
    setParams({}, { replace: true });
    setTimeout(() => document.getElementById("radio")?.scrollIntoView({ block: "start", behavior: "smooth" }), 400);
  }, [params, setParams, toast, qc]);
  const loc = useLocation();
  useEffect(() => {
    if (!loc.hash) return;
    const t = setTimeout(() => document.getElementById(loc.hash.slice(1))?.scrollIntoView({ block: "start", behavior: "smooth" }), 300);
    return () => clearTimeout(t);
  }, [loc.hash]);
  const hangar = useHangar();
  const ownedBlades = new Set(hangar.data?.items.filter((i) => i.category === "blade" && i.owned).map((i) => i.value) ?? BLADES.slice(0, 5));
  const sessions = useSessions();
  const [showLog, setShowLog] = useState(false);
  const log = useSecurityLog();

  const [name, setName] = useState(user.display_name);
  const [modal, setModal] = useState<null | "passkey" | "password" | "delete" | "logout">(null);
  const [pw, setPw] = useState("");
  const [pw2, setPw2] = useState("");
  const [pkName, setPkName] = useState("iPhone");
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [cal, setCal] = useState<{ url: string; webcal_url: string } | null>(null);
  const [pendingSync, setPendingSync] = useState(0);

  const closeModal = () => { setModal(null); setPw(""); setPw2(""); setErr(null); };
  const patch = (body: Parameters<typeof update.mutate>[0], msg?: string) =>
    update.mutate(body, { onSuccess: () => msg && toast(msg), onError: (e) => toast(errorMessage(e), "error") });

  async function addPasskey() {
    setBusy(true);
    setErr(null);
    try {
      const optionsJSON = await api<Parameters<typeof startRegistration>[0]["optionsJSON"]>("/auth/passkeys/register/options", { method: "POST", body: { password: pw } });
      const credential = await startRegistration({ optionsJSON });
      await api("/auth/passkeys/register/verify", { method: "POST", body: { credential, name: pkName.trim() || "Passkey" } });
      await qc.invalidateQueries({ queryKey: keys.passkeys });
      await qc.invalidateQueries({ queryKey: keys.me });
      toast("Passkey added. Next time, sign in with Face ID.");
      closeModal();
    } catch (e) {
      setErr(errorMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function changePassword() {
    setBusy(true);
    setErr(null);
    try {
      const r = await api<{ other_sessions_revoked: number }>("/auth/password", { method: "POST", body: { current_password: pw, new_password: pw2 } });
      toast(`Password updated.${r.other_sessions_revoked ? ` Signed out ${r.other_sessions_revoked} other session(s).` : ""}`);
      await qc.invalidateQueries({ queryKey: keys.sessions });
      closeModal();
    } catch (e) {
      setErr(errorMessage(e));
    } finally {
      setBusy(false);
    }
  }

  async function deleteAccount() {
    setBusy(true);
    setErr(null);
    try {
      await api("/account/delete", { method: "POST", body: { password: pw } });
      await logout().catch(() => undefined);
      setUser(null);
      localStorage.removeItem("rebelrun-has-account");
    } catch (e) {
      setErr(errorMessage(e));
      setBusy(false);
    }
  }

  async function exportData() {
    try {
      const res = await fetch("/api/account/export", { credentials: "same-origin" });
      if (!res.ok) throw new Error("Export failed");
      const blob = await res.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `rebelrun-export-${new Date().toISOString().slice(0, 10)}.json`;
      a.click();
      setTimeout(() => URL.revokeObjectURL(url), 2000);
    } catch (e) {
      toast(errorMessage(e), "error");
    }
  }

  async function createCalendar() {
    try {
      setCal(await api<{ url: string; webcal_url: string }>("/account/calendar", { method: "POST" }));
      await qc.invalidateQueries({ queryKey: keys.me });
    } catch (e) {
      toast(errorMessage(e), "error");
    }
  }

  async function revokeCalendar() {
    try {
      await api("/account/calendar", { method: "DELETE" });
      setCal(null);
      await qc.invalidateQueries({ queryKey: keys.me });
      toast("Calendar link revoked.");
    } catch (e) {
      toast(errorMessage(e), "error");
    }
  }

  async function confirmLogout() {
    const q = await outbox();
    setPendingSync(q.length);
    if (q.length) setModal("logout");
    else await logout();
  }

  return (
    <main className="page">
      <PageTitle kicker="Pilot" title="Settings" />

      <section className="holo stack">
        <span className="label">Profile</span>
        <Field label="Pilot name">
          <div className="row">
            <input className="input" value={name} maxLength={40} onChange={(e) => setName(e.target.value)} />
            <button className="btn btn--ghost btn--sm" disabled={!name.trim() || name === user.display_name} onClick={() => patch({ display_name: name.trim() }, "Name updated.")}>Save</button>
          </div>
        </Field>
        <div className="field">
          <span>Blade colour</span>
          <div className="blade-picker" role="radiogroup" aria-label="Blade colour">
            {BLADES.filter((b) => ownedBlades.has(b)).map((b) => (
              <button key={b} type="button" role="radio" aria-checked={p.blade_color === b} data-blade={b} className={`blade-swatch${p.blade_color === b ? " on" : ""}`} onClick={() => patch({ blade_color: b })}>
                <i /><span>{b}</span>
              </button>
            ))}
          </div>
          <Link to="/galaxy?tab=hangar" className="small">Unlock rare blade crystals, droid skins and ships in the hangar →</Link>
        </div>
        <div className="field">
          <span>Units</span>
          <Segmented label="Units" value={p.units} onChange={(u) => patch({ units: u })} options={[{ value: "km", label: "Kilometres" }, { value: "mi", label: "Miles" }]} />
        </div>
        <span className="small dim">{user.email}</span>
      </section>

      <section className="holo stack">
        <span className="label">Training plan</span>
        <p className="small dim">
          Missed a few weeks, changed race, or feeling stronger than expected? Recalibrate — your logged runs and XP stay.
        </p>
        <Link to="/plan/edit" className="btn btn--ghost btn--block"><Icon name="edit" size={18} /> Recalibrate plan</Link>
      </section>

      <section className="holo stack" id="focus">
        <span className="label">Training focus</span>
        <div className="row">
          <Icon name={p.training_focus === "bodyweight" ? "anvil" : "k_long"} className="blade-text" />
          <div className="grow">
            <b>{p.training_focus === "bodyweight" ? "Bodyweight first" : "Marathon"}</b>
            <p className="small dim">
              {p.training_focus === "bodyweight"
                ? "Forge strength sessions lead your plan, with a few easy runs, monthly trials and a daily steps goal."
                : "Your marathon build leads the plan. The Forge turns the plan into a full bodyweight program for weight loss and strength."}
            </p>
          </div>
        </div>
        <Link to="/forge" className="btn btn--ghost btn--block"><Icon name="anvil" size={18} /> {p.training_focus === "bodyweight" ? "Program settings" : "Explore the Forge"}</Link>
      </section>

      <BodySettingsSection />

      <CityPicker current={p.weather_city ?? null} />

      <RadioSettings status={spotify.data} />

      <section className="holo stack">
        <span className="label">iPhone Calendar reminders</span>
        <p className="small dim">Subscribe to your missions in the Calendar app to get native reminders at your mission time.</p>
        <Field label="Mission time">
          <input className="input" type="time" value={p.reminder_time} onChange={(e) => e.target.value && patch({ reminder_time: e.target.value })} />
        </Field>
        {cal ? (
          <div className="stack stack--sm">
            <a className="btn btn--primary btn--block" href={cal.webcal_url}><Icon name="calendar" /> Add to Calendar</a>
            <button className="btn btn--ghost btn--sm" onClick={() => navigator.clipboard?.writeText(cal.url).then(() => toast("Link copied."))}><Icon name="copy" size={16} /> Copy link</button>
            <p className="tiny faint">This private link is shown once. Anyone with it can see your missions — revoke it if it leaks.</p>
          </div>
        ) : (
          <button className="btn btn--ghost btn--block" onClick={createCalendar}>
            <Icon name="calendar" size={18} /> {user.calendar_enabled ? "Generate a new link" : "Create calendar link"}
          </button>
        )}
        {user.calendar_enabled && <button className="linkish small" onClick={revokeCalendar}>Revoke calendar link</button>}
      </section>

      <section className="holo stack">
        <span className="label">Security</span>
        <div className="list">
          <div className="list-row">
            <Icon name="faceid" className="blade-text" />
            <div className="grow">
              <b>Passkeys (Face ID)</b>
              <div className="small dim">Phishing-proof sign-in stored in your iCloud Keychain.</div>
            </div>
          </div>
          {passkeys.data?.passkeys.map((k) => (
            <div key={k.id} className="list-row">
              <Icon name="key" size={18} className="faint" />
              <div className="grow">
                <div>{k.name}{k.backed_up && <span className="chip" style={{ marginLeft: 8 }}>synced</span>}</div>
                <div className="tiny faint">Added {when(k.created_at)} · last used {when(k.last_used_at)}</div>
              </div>
              <button className="btn btn--icon btn--ghost" aria-label={`Remove ${k.name}`} onClick={async () => {
                try {
                  await api(`/auth/passkeys/${k.id}`, { method: "DELETE" });
                  await qc.invalidateQueries({ queryKey: keys.passkeys });
                  toast("Passkey removed.");
                } catch (e) { toast(errorMessage(e), "error"); }
              }}><Icon name="trash" size={18} /></button>
            </div>
          ))}
        </div>
        {passkeysSupported() ? (
          <button className="btn btn--primary btn--block" onClick={() => setModal("passkey")}><Icon name="plus" /> Add Face ID passkey</button>
        ) : <p className="small faint">This browser doesn't support passkeys.</p>}
        <button className="btn btn--ghost btn--block" onClick={() => setModal("password")}><Icon name="lock" size={18} /> Change password</button>
      </section>

      <section className="holo stack">
        <div className="row row--between">
          <span className="label">Active sessions</span>
          {(sessions.data?.sessions.length ?? 0) > 1 && (
            <button className="linkish small" onClick={async () => {
              const r = await api<{ revoked: number }>("/auth/sessions/revoke-others", { method: "POST" });
              await qc.invalidateQueries({ queryKey: keys.sessions });
              toast(`Signed out ${r.revoked} other session(s).`);
            }}>Sign out others</button>
          )}
        </div>
        <div className="list">
          {sessions.data?.sessions.map((s) => (
            <div key={s.id} className="list-row">
              <Icon name={s.method === "passkey" ? "faceid" : "key"} size={18} className={s.current ? "blade-text" : "faint"} />
              <div className="grow">
                <div>{deviceName(s.user_agent)} {s.current && <span className="chip chip--blade" style={{ marginLeft: 6 }}>This device</span>}</div>
                <div className="tiny faint">Active {when(s.last_seen_at)} · {s.ip ?? "unknown IP"}</div>
              </div>
              {!s.current && (
                <button className="btn btn--icon btn--ghost" aria-label="Sign out session" onClick={async () => {
                  await api(`/auth/sessions/${s.id}`, { method: "DELETE" });
                  await qc.invalidateQueries({ queryKey: keys.sessions });
                }}><Icon name="x" size={18} /></button>
              )}
            </div>
          ))}
        </div>
        <button className="linkish small" onClick={() => setShowLog(!showLog)}>{showLog ? "Hide" : "Show"} security log</button>
        {showLog && (
          <div className="list">
            {log.data?.events.map((e, i) => (
              <div key={i} className="list-row">
                <Icon name={e.event.includes("fail") || e.event.includes("denied") || e.event.includes("locked") ? "warning" : "shield"} size={16} className={e.event.includes("fail") || e.event.includes("locked") ? "gold" : "faint"} />
                <div className="grow small">{EVENT_LABEL[e.event] ?? e.event}<div className="tiny faint">{when(e.at)} · {deviceName(e.user_agent)} · {e.ip}</div></div>
              </div>
            ))}
          </div>
        )}
      </section>

      <section className="holo stack">
        <span className="label">Your data</span>
        <button className="btn btn--ghost btn--block" onClick={exportData}><Icon name="download" size={18} /> Export all data (JSON)</button>
        <button className="btn btn--ghost btn--block" onClick={confirmLogout}><Icon name="logout" size={18} /> Sign out</button>
        <button className="btn btn--danger btn--block" onClick={() => setModal("delete")}><Icon name="trash" size={18} /> Delete account</button>
      </section>

      <p className="center tiny faint">Rebel Run v1.0 · Built for one pilot. No trackers, no ads, no third-party maps.</p>

      <Modal open={modal === "passkey"} onClose={closeModal} label="Add passkey">
        <div className="stack">
          <h2>Add a Face ID passkey</h2>
          <p className="small dim">Confirm your password, then approve with Face ID. The key stays in your iCloud Keychain — Rebel Run only stores a public key.</p>
          <Field label="Name"><input className="input" value={pkName} onChange={(e) => setPkName(e.target.value)} maxLength={60} /></Field>
          <Field label="Current password"><input className="input" type="password" autoComplete="current-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field>
          {err && <div className="form-error">{err}</div>}
          <button className="btn btn--primary btn--block" disabled={busy || !pw} onClick={addPasskey}><Icon name="faceid" /> {busy ? "Waiting for Face ID…" : "Continue"}</button>
        </div>
      </Modal>
      <Modal open={modal === "password"} onClose={closeModal} label="Change password">
        <div className="stack">
          <h2>Change password</h2>
          <Field label="Current password"><input className="input" type="password" autoComplete="current-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field>
          <Field label="New password" hint="12+ characters. Other devices will be signed out."><input className="input" type="password" autoComplete="new-password" value={pw2} onChange={(e) => setPw2(e.target.value)} /></Field>
          {err && <div className="form-error">{err}</div>}
          <button className="btn btn--primary btn--block" disabled={busy || !pw || pw2.length < 12} onClick={changePassword}>Update password</button>
        </div>
      </Modal>
      <Modal open={modal === "delete"} onClose={closeModal} label="Delete account">
        <div className="stack">
          <h2>Delete your account?</h2>
          <p className="small dim">This permanently erases your profile, plans, runs, achievements and sessions from this base. Export your data first if you want a copy.</p>
          <Field label="Password"><input className="input" type="password" autoComplete="current-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field>
          {err && <div className="form-error">{err}</div>}
          <button className="btn btn--danger btn--block" disabled={busy || !pw} onClick={deleteAccount}>Delete forever</button>
        </div>
      </Modal>
      <Modal open={modal === "logout"} onClose={closeModal} label="Sign out" center>
        <div className="stack">
          <h2>Unsynced runs</h2>
          <p className="small dim">{pendingSync} run(s) recorded offline haven't synced yet. Signing out deletes them from this device.</p>
          <button className="btn btn--danger btn--block" onClick={() => void logout()}>Sign out anyway</button>
          <button className="btn btn--ghost btn--block" onClick={closeModal}>Stay signed in</button>
        </div>
      </Modal>
    </main>
  );
}

function BodySettingsSection() {
  const q = useBody();
  const save = useSaveBodySettings();
  const toast = useToast();
  const s = q.data?.settings;
  const [height, setHeight] = useState<string | null>(null);
  const [year, setYear] = useState<string | null>(null);
  if (!s) return null;
  const h = height ?? (s.height_cm != null ? String(s.height_cm) : "");
  const y = year ?? (s.birth_year != null ? String(s.birth_year) : "");
  const run = (patch: Parameters<typeof save.mutate>[0], msg?: string) =>
    save.mutate(patch, { onSuccess: () => msg && toast(msg), onError: (e) => toast(errorMessage(e), "error") });
  return (
    <section className="holo stack" id="weight-journey">
      <span className="label">Weight journey</span>
      <label className="toggle-row">
        <span className="grow">
          <b>Weight-loss journey</b>
          <span className="small dim" style={{ display: "block" }}>Weigh-ins, a fuel plan tied to your training, and strength &amp; mobility rewards.</span>
        </span>
        <input type="checkbox" className="toggle" checked={s.enabled}
          onChange={(e) => run({ enabled: e.target.checked }, e.target.checked ? "Weight journey on." : "Weight journey off. Your data stays until you delete it.")} />
      </label>
      {s.enabled && (
        <>
          <div className="field">
            <span>Show</span>
            <Segmented label="Show" value={s.display} onChange={(v) => run({ display: v })}
              options={[{ value: "numbers", label: "Numbers" }, { value: "trend", label: "Trend only" }]} />
            <span className="small dim">"Trend only" hides kilograms everywhere and shows the direction instead.</span>
          </div>
          <div className="grid-2">
            <Field label="Height (cm)">
              <input className="input" inputMode="numeric" value={h} onChange={(e) => setHeight(e.target.value)}
                onBlur={() => h !== String(s.height_cm ?? "") && run({ height_cm: h ? Number(h) : null }, "Height saved.")} />
            </Field>
            <Field label="Birth year">
              <input className="input" inputMode="numeric" value={y} onChange={(e) => setYear(e.target.value)}
                onBlur={() => y !== String(s.birth_year ?? "") && run({ birth_year: y ? Number(y) : null }, "Birth year saved.")} />
            </Field>
          </div>
          <div className="field">
            <span>Sex (for the energy estimate)</span>
            <Segmented label="Sex" value={s.sex ?? ""} onChange={(v) => run({ sex: v ? (v as "female" | "male") : null })}
              options={[{ value: "", label: "Not set" }, { value: "female", label: "Female" }, { value: "male", label: "Male" }]} />
          </div>
          <Link to="/body" className="btn btn--ghost btn--block"><Icon name="chevronRight" size={18} /> Open weight journey</Link>
        </>
      )}
      {!s.enabled && <Link to="/body" className="small">What is it? →</Link>}
    </section>
  );
}

