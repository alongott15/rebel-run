import { useCallback, useEffect, useMemo, useReducer, useRef, useState } from "react";
import { useNavigate, useSearchParams } from "react-router";
import { useQueryClient } from "@tanstack/react-query";
import { useUser } from "../auth/AuthContext";
import { api, errorMessage, NetworkError } from "../lib/api";
import { beep, chirp, say, setCrew, setVoice, speak, unlockAudio } from "../lib/audio";
import { CREW, fill, pick, PLANET_CAST, type Character } from "../lib/crew";
import { slotFor, spotifyPlay, useSpotifyStatus } from "../lib/spotify";
import { NowPlayingBar, SoundtrackRow } from "../components/Music";
import { clock, dist, distLabel, KIND_LABEL, KM_PER_MI, missionTarget, pace, paceLabel, toKm } from "../lib/format";
import { buildTimeline, cueFor, phaseAt } from "../lib/intervals";
import { clearActiveRun, enqueueRun, loadActiveRun, saveActiveRun } from "../lib/offline";
import { isIOS } from "../lib/platform";
import { useDashboard, useInvalidateGame, useMission } from "../lib/queries";
import { RunTracker as Tracker, type TrackerSnapshot } from "../lib/tracker";
import { rewardTitle, type Mission, type Reward, type RunSaveResponse } from "../lib/types";
import { acquireWakeLock, releaseWakeLock, wakeLockSupported } from "../lib/wakelock";
import { BladeBar } from "../components/BladeBar";
import { Hyperspace, RewardModal } from "../components/Cinematics";
import { Icon, KindIcon } from "../components/Icon";
import { Field, Modal, TopBar, useToast } from "../components/ui";

type Stage = "setup" | "countdown" | "active" | "summary";

const RPE_LABELS: Record<number, string> = {
  1: "Barely moving", 2: "Very easy", 3: "Easy", 4: "Conversational", 5: "Steady",
  6: "Moderate", 7: "Hard", 8: "Very hard", 9: "Near max", 10: "All out",
};

function readPref(key: string): boolean {
  try {
    return localStorage.getItem(key) !== "0";
  } catch {
    return true;
  }
}

function writePref(key: string, on: boolean) {
  try {
    localStorage.setItem(key, on ? "1" : "0");
  } catch {
    /* storage unavailable */
  }
}

export function RunTracker() {
  const user = useUser();
  const units = user.profile.units;
  const nav = useNavigate();
  const toast = useToast();
  const qc = useQueryClient();
  const invalidate = useInvalidateGame();
  const [params] = useSearchParams();
  const dash = useDashboard();

  const trackerRef = useRef<Tracker | null>(null);
  if (!trackerRef.current) trackerRef.current = new Tracker();
  const tracker = trackerRef.current;
  const [, force] = useReducer((x: number) => x + 1, 0);

  const [stage, setStage] = useState<Stage>("setup");
  const [count, setCount] = useState(3);
  const [voice, setVoiceState] = useState(() => readPref("rebelrun-voice"));
  const [crewOn, setCrewState] = useState(() => readPref("rebelrun-crew"));
  const [restorable, setRestorable] = useState<TrackerSnapshot | null>(null);
  const [confirmEnd, setConfirmEnd] = useState(false);
  const [confirmDiscard, setConfirmDiscard] = useState(false);
  const [missionId, setMissionId] = useState<string | null>(params.get("mission"));
  const [reward, setReward] = useState<{ reward: Reward; runId: string; title: string; boss?: string } | null>(null);
  const [jump, setJump] = useState(false);

  // Summary form
  const [fueled, setFueled] = useState<boolean | null>(null);
  const [rpe, setRpe] = useState<number | null>(null);
  const [notes, setNotes] = useState("");
  const [distInput, setDistInput] = useState("");
  const [saving, setSaving] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);

  // Available missions: this week's unfinished running missions up to today.
  const options: Mission[] = useMemo(() => {
    const ms = dash.data?.week.missions ?? [];
    return ms.filter((m) => m.kind !== "strength" && !m.run && m.status !== "skipped" && m.date <= (dash.data?.today ?? ""));
  }, [dash.data]);

  useEffect(() => {
    if (missionId || !dash.data || stage !== "setup") return;
    const today = dash.data.today_missions.find((m) => m.kind !== "strength" && !m.run);
    if (today) setMissionId(today.id);
  }, [dash.data, missionId, stage]);

  const spotify = useSpotifyStatus();
  const missionQ = useMission(missionId ?? "");
  const mission = missionId ? missionQ.data ?? options.find((m) => m.id === missionId) ?? null : null;
  const timeline = useMemo(() => buildTimeline(mission?.structure), [mission?.structure]);
  const slot = slotFor(mission?.kind);

  // Lifecycle: subscribe, warm up GPS, look for an interrupted run.
  useEffect(() => {
    tracker.onCheckpoint = (s) => void saveActiveRun(s);
    const unsub = tracker.subscribe(force);
    tracker.warmUpGps();
    loadActiveRun<TrackerSnapshot>().then((snap) => {
      if (snap && (snap.state === "running" || snap.state === "paused") && Date.now() - snap.startedAt < 10 * 3600 * 1000) {
        setRestorable(snap);
      }
    });
    return () => {
      unsub();
      tracker.stopGps();
      releaseWakeLock();
      window.speechSynthesis?.cancel();
    };
  }, [tracker]);

  // 1 Hz UI tick while running.
  useEffect(() => {
    if (stage !== "active") return;
    const id = window.setInterval(force, 1000);
    return () => window.clearInterval(id);
  }, [stage]);

  // Warn before closing the page mid-run.
  useEffect(() => {
    if (stage !== "active") return;
    const handler = (e: BeforeUnloadEvent) => { e.preventDefault(); };
    window.addEventListener("beforeunload", handler);
    return () => window.removeEventListener("beforeunload", handler);
  }, [stage]);

  // ------------------------------------------------------------- audio cues
  const lastPhase = useRef(-1);
  const lastBeep = useRef(-1);
  const lastUnit = useRef(0);
  const targetAnnounced = useRef(false);
  const tauntMarks = useRef<Set<number>>(new Set());
  const snap = tracker.snap;
  const moving = tracker.movingSec();
  const distanceKm = snap.distanceM / 1000;
  const current = phaseAt(timeline, moving);

  // Voice crew: this planet's rebel ally, BX-42, and the boss on long runs.
  const planetCode = mission?.planet ?? dash.data?.plan?.planet.code;
  const cast = planetCode ? PLANET_CAST[planetCode] : undefined;
  const ally: Character = CREW[cast?.ally ?? "bx42"];
  const boss: Character | undefined = mission && cast && (mission.kind === "long" || mission.kind === "race") ? CREW[cast.boss] : undefined;
  const crewSay = (c: Character, text: string | undefined, important = false) => {
    if (!crewOn || !text) return;
    say(fill(text, user.display_name), c.voice, !important);
  };

  useEffect(() => {
    if (stage !== "active" || snap.state !== "running") return;
    if (current) {
      if (current.index !== lastPhase.current) {
        if (lastPhase.current !== -1 || current.index > 0 || moving < 5) {
          chirp();
          speak(cueFor(current.phase));
        }
        lastPhase.current = current.index;
      }
      if (current.remaining !== null) {
        const r = Math.ceil(current.remaining);
        if (r <= 3 && r >= 1 && r !== lastBeep.current) {
          beep(r === 1 ? 1100 : 880, 120);
          lastBeep.current = r;
        }
        if (r > 3) lastBeep.current = -1;
      }
    }
    const unitKm = units === "mi" ? KM_PER_MI : 1;
    const whole = Math.floor(distanceKm / unitKm);
    if (whole > lastUnit.current) {
      lastUnit.current = whole;
      const avg = moving / Math.max(distanceKm, 0.001);
      const p = pace(avg, units).split(":");
      say(`${whole} ${units === "mi" ? (whole === 1 ? "mile" : "miles") : (whole === 1 ? "kilometre" : "kilometres")}. Average pace ${Number(p[0])} ${p[1]}.`);
      const speaker = whole % 2 === 1 ? ally : CREW.bx42;
      crewSay(speaker, pick(speaker.km, whole));
    }
    const target = mission?.phase !== "foundation" ? mission?.target_distance_km ?? null : null;
    if (boss && target) {
      [0.25, 0.5, 0.75].forEach((mark, i) => {
        if (distanceKm / target >= mark && !tauntMarks.current.has(mark)) {
          tauntMarks.current.add(mark);
          crewSay(boss, boss.taunts?.[i], true);
        }
      });
    }
    if (!targetAnnounced.current && target && distanceKm >= target) {
      targetAnnounced.current = true;
      setTimeout(() => {
        speak("Target distance reached. Mission objective complete. Cool down when ready.");
        if (boss) crewSay(boss, pick(boss.defeat, Date.now()), true);
        crewSay(ally, pick(ally.target, Date.now()), true);
      }, 2500);
    }
  });

  // ------------------------------------------------------------- actions
  const begin = useCallback(async () => {
    unlockAudio();
    setVoice(voice);
    setCrew(crewOn);
    void acquireWakeLock();
    tracker.warmUpGps();
    setStage("countdown");
    for (let i = 3; i >= 1; i--) {
      setCount(i);
      beep(660, 150);
      await new Promise((r) => setTimeout(r, 1000));
    }
    setJump(true);
    beep(1100, 300);
    const sp = spotify.data;
    if (sp?.connected && sp.premium && sp.settings.autoplay && sp.settings[slot]) {
      spotifyPlay(slot).catch((e) => toast(errorMessage(e), "error"));
    }
    lastPhase.current = -1;
    lastUnit.current = 0;
    targetAnnounced.current = false;
    tauntMarks.current = new Set();
    tracker.start(missionId);
    if (!timeline.length) speak(mission ? `Mission started. ${mission.title}.` : "Free flight started.");
    // Crew briefing after the first interval cue has been spoken.
    setTimeout(() => {
      if (mission?.kind === "race") {
        crewSay(CREW.vela, CREW.vela.start?.[0], true);
        crewSay(CREW.vane, CREW.vane.intro, true);
      } else {
        crewSay(ally, pick(ally.start, Date.now()), true);
        if (boss) crewSay(boss, boss.intro, true);
      }
    }, timeline.length ? 4500 : 1800);
    setStage("active");
  }, [voice, crewOn, tracker, missionId, timeline.length, mission, ally, boss, spotify.data, slot, toast]);

  const resumeInterrupted = () => {
    if (!restorable) return;
    unlockAudio();
    setVoice(voice);
    setCrew(crewOn);
    void acquireWakeLock();
    tracker.snap = restorable;
    setMissionId(restorable.missionId);
    tracker.restore();
    lastUnit.current = Math.floor(restorable.distanceM / 1000 / (units === "mi" ? KM_PER_MI : 1));
    setRestorable(null);
    setStage("active");
  };

  const finish = () => {
    setConfirmEnd(false);
    tracker.finish();
    releaseWakeLock();
    speak("Mission ended. Great flying.");
    setDistInput(dist(tracker.snap.distanceM / 1000, units, 2));
    setStage("summary");
  };

  const discard = async () => {
    setConfirmDiscard(false);
    tracker.discard();
    await clearActiveRun();
    releaseWakeLock();
    nav("/", { replace: true });
  };

  const save = async () => {
    setSaving(true);
    setSaveError(null);
    const s = tracker.snap;
    const enteredKm = toKm(Number(distInput.replace(",", ".")), units);
    const segments = s.segments.filter((seg) => seg.length > 0);
    const pts = segments.reduce((n, seg) => n + seg.length, 0);
    const body: Record<string, unknown> = {
      client_id: s.clientId,
      started_at: new Date(s.startedAt).toISOString(),
      distance_km: Math.round(enteredKm * 1000) / 1000,
      duration_sec: Math.max(30, Math.round(tracker.movingSec())),
      elapsed_sec: Math.round(tracker.elapsedSec()),
      source: pts >= 2 ? "gps" : "manual",
      rpe,
      notes: notes.trim() || null,
      workout_id: missionId,
      ...(fueled !== null ? { fueled } : {}),
      ...(pts >= 2 ? { segments } : {}),
    };
    try {
      const res = await api<RunSaveResponse>("/runs", { method: "POST", body });
      await clearActiveRun();
      await invalidate();
      qc.removeQueries({ queryKey: ["mission"] });
      const defeated = res.mission_status === "completed" && boss ? boss.code : undefined;
      if (res.reward) setReward({ reward: res.reward, runId: res.run.id, title: rewardTitle(res.mission_status), boss: defeated });
      else nav(`/logbook/${res.run.id}`, { replace: true });
    } catch (e) {
      if (e instanceof NetworkError) {
        await enqueueRun(body);
        await clearActiveRun();
        toast("No signal — run saved to your ship's log and will sync automatically.");
        nav("/", { replace: true });
      } else {
        setSaveError(errorMessage(e));
      }
    } finally {
      setSaving(false);
    }
  };

  // ------------------------------------------------------------- render
  const gps = tracker.gps;
  const gpsText = {
    off: "GPS off",
    searching: "Searching for satellites…",
    weak: `Weak signal ±${gps.accuracy ?? "?"} m — wait a moment in the open`,
    good: `GPS locked ±${gps.accuracy ?? "?"} m`,
    denied: "Location access denied — running as a timer. Enable Location for Safari websites in iPhone Settings to track distance.",
    unavailable: "GPS unavailable — running as a timer only.",
  }[gps.status];

  if (stage === "summary" || reward) {
    const km = toKm(Number(distInput.replace(",", ".")) || 0, units);
    const movingSec = tracker.movingSec();
    return (
      <main className="page page--bare">
        <TopBar title="Debrief" />
        <section className="holo holo--hud stack">
          <span className="label">{mission ? mission.title : "Free flight"}</span>
          <div className="grid-3">
            <div className="stat"><span className="stat__value">{dist(km, units, 2)}<small>{distLabel(units)}</small></span><span className="stat__label">Distance</span></div>
            <div className="stat"><span className="stat__value">{clock(movingSec)}</span><span className="stat__label">Time</span></div>
            <div className="stat"><span className="stat__value">{pace(km > 0 ? movingSec / km : null, units)}</span><span className="stat__label">Avg {paceLabel(units)}</span></div>
          </div>
        </section>
        <Field label={`Distance (${distLabel(units)})`} hint={tracker.pointCount() >= 2 ? "Measured by GPS — correct it if needed." : "No GPS track — enter the distance you ran."}>
          <input className="input" inputMode="decimal" value={distInput} onChange={(e) => setDistInput(e.target.value)} />
        </Field>
        <div className="field">
          <span>How hard did it feel? {rpe ? <b className="blade-text">· {rpe} {RPE_LABELS[rpe]}</b> : null}</span>
          <div className="rpe-grid" role="radiogroup" aria-label="Effort (RPE)">
            {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
              <button key={n} type="button" role="radio" aria-checked={rpe === n} className={`rpe rpe--${n}`} onClick={() => setRpe(n)}>{n}</button>
            ))}
          </div>
        </div>
        {(() => {
          const sel = options.find((o) => o.id === missionId) ?? (mission?.id === missionId ? mission : undefined);
          if (!sel || (sel.kind !== "long" && sel.kind !== "race")) return null;
          return (
            <div className="field">
              <span>Did you fuel this boss fight? <span className="dim">(eaten before, carbs during if over 75 min)</span></span>
              <div className="grid-2">
                <button type="button" className={`btn btn--sm ${fueled === true ? "btn--primary" : "btn--ghost"}`} aria-pressed={fueled === true} onClick={() => setFueled(true)}>Yes, fuelled</button>
                <button type="button" className={`btn btn--sm ${fueled === false ? "btn--primary" : "btn--ghost"}`} aria-pressed={fueled === false} onClick={() => setFueled(false)}>Not really</button>
              </div>
            </div>
          );
        })()}
        <div className="field">
          <span>Mission</span>
          <select className="select" value={missionId ?? ""} onChange={(e) => setMissionId(e.target.value || null)}>
            <option value="">Free run (no mission)</option>
            {mission && !options.some((o) => o.id === mission.id) && <option value={mission.id}>{mission.title}</option>}
            {options.map((o) => <option key={o.id} value={o.id}>{o.title} · {missionTarget(o, units)}</option>)}
          </select>
        </div>
        <Field label="Captain's log (optional)">
          <textarea className="textarea" value={notes} onChange={(e) => setNotes(e.target.value)} maxLength={2000} placeholder="How did it go? Weather, legs, mood…" />
        </Field>
        {saveError && <div className="form-error" role="alert">{saveError}</div>}
        <button className="btn btn--primary btn--block" onClick={save} disabled={saving || !(km > 0.05)}>
          <Icon name="check" /> {saving ? "Transmitting…" : "Save to logbook"}
        </button>
        <button className="linkish small" onClick={() => setConfirmDiscard(true)}>Discard this run</button>
        <Modal open={confirmDiscard} onClose={() => setConfirmDiscard(false)} label="Discard run" center>
          <div className="stack">
            <h2>Discard this run?</h2>
            <p className="dim small">It won't be saved and earns no XP. This can't be undone.</p>
            <button className="btn btn--danger btn--block" onClick={discard}>Discard</button>
            <button className="btn btn--ghost btn--block" onClick={() => setConfirmDiscard(false)}>Keep it</button>
          </div>
        </Modal>
        <RewardModal
          reward={reward?.reward ?? null}
          title={reward?.title ?? "Run logged"}
          boss={reward?.boss}
          onClose={() => nav(reward ? `/logbook/${reward.runId}` : "/", { replace: true })}
        />
      </main>
    );
  }

  if (stage === "active" || stage === "countdown") {
    const paused = snap.state === "paused";
    const curPace = tracker.currentPace();
    const avgPace = distanceKm > 0.05 ? moving / distanceKm : null;
    const target = mission?.phase === "foundation" ? null : mission?.target_distance_km ?? null;
    const targetSec = mission?.target_duration_sec ?? null;
    const progress = target ? distanceKm / target : targetSec ? moving / targetSec : 0;
    const ph = current?.phase;
    const effort = ph && ["run", "fast", "hill"].includes(ph.kind);
    return (
      <main className={`run-screen${paused ? " is-paused" : ""}`}>
        {jump && <Hyperspace duration={900} onDone={() => setJump(false)} />}
        {stage === "countdown" && (
          <div className="countdown" aria-live="assertive"><span key={count} className="countdown__n">{count}</span></div>
        )}
        <header className="run-screen__top">
          <div className="row" style={{ gap: 8 }}>
            {mission && <KindIcon kind={mission.kind} size={18} />}
            <span className="small">{mission ? mission.title : "Free flight"}</span>
          </div>
          <span className={`gps-pill gps-pill--${gps.status}`}><Icon name="gps" size={14} /> {gps.status === "good" ? `±${gps.accuracy}m` : gps.status}</span>
        </header>

        {ph && (
          <section className={`phase-panel${effort ? " is-effort" : ""} phase--${ph.kind}`}>
            <span className="label">{ph.rep && ph.reps && ph.reps > 1 ? `Rep ${ph.rep} / ${ph.reps}` : "Current phase"}</span>
            <div className="phase-panel__name">{ph.label}</div>
            {current?.remaining != null && <div className="phase-panel__time num">{clock(current.remaining)}</div>}
            {timeline[current!.index + 1] && <span className="small dim">Next: {timeline[current!.index + 1].label}</span>}
          </section>
        )}

        <section className="run-metrics">
          <div className="run-metric run-metric--hero">
            <span className="num">{clock(moving)}</span>
            <span className="stat__label">Time</span>
          </div>
          <div className="run-metric">
            <span className="num">{dist(distanceKm, units, 2)}</span>
            <span className="stat__label">{distLabel(units)}</span>
          </div>
          <div className="run-metric">
            <span className="num">{pace(curPace, units)}</span>
            <span className="stat__label">Pace {paceLabel(units)}</span>
          </div>
          <div className="run-metric">
            <span className="num">{pace(avgPace, units)}</span>
            <span className="stat__label">Avg {paceLabel(units)}</span>
          </div>
          <div className="run-metric">
            <span className="num">{clock(tracker.elapsedSec())}</span>
            <span className="stat__label">Elapsed</span>
          </div>
        </section>

        {(target || targetSec) && (
          <section className="stack stack--sm" style={{ padding: "0 4px" }}>
            <div className="row row--between tiny dim">
              <span>Mission objective</span>
              <span>{target ? `${dist(target, units)} ${distLabel(units)}` : clock(targetSec!)}</span>
            </div>
            <BladeBar value={progress} label="Mission progress" />
          </section>
        )}

        <NowPlayingBar status={spotify.data} slot={slot}
          onPower={() => crewSay(CREW.bx42, "Power song engaged. Thrusters to maximum!", true)} />

        <div className="run-controls">
          {paused ? (
            <>
              <button className="ctrl ctrl--resume" onClick={() => { tracker.resume(); speak("Resuming."); }} aria-label="Resume">
                <Icon name="play" size={34} />
              </button>
              <button className="ctrl ctrl--stop" onClick={() => setConfirmEnd(true)} aria-label="Finish run">
                <Icon name="stop" size={30} />
              </button>
            </>
          ) : (
            <button className="ctrl ctrl--pause" onClick={() => { tracker.pause(); speak("Paused."); }} disabled={stage !== "active"} aria-label="Pause">
              <Icon name="pause" size={34} strokeWidth={3} />
            </button>
          )}
        </div>
        {paused && <p className="center small dim">Paused · tap ■ to finish</p>}

        <Modal open={confirmEnd} onClose={() => setConfirmEnd(false)} label="End run" center>
          <div className="stack">
            <h2>End mission?</h2>
            <p className="dim small">{dist(distanceKm, units, 2)} {distLabel(units)} in {clock(moving)}.</p>
            <button className="btn btn--primary btn--block" onClick={finish}>Finish &amp; debrief</button>
            <button className="btn btn--ghost btn--block" onClick={() => setConfirmEnd(false)}>Keep going</button>
          </div>
        </Modal>
      </main>
    );
  }

  // ------------------------------------------------------------- setup
  return (
    <main className="page page--bare">
      <TopBar back="/" title="Launch bay" />
      {restorable && (
        <section className="holo holo--accent stack">
          <b>Interrupted run found</b>
          <p className="small dim">
            {dist(restorable.distanceM / 1000, units, 2)} {distLabel(units)} recorded. iOS may have paused Rebel Run in the background — resume where you left off?
          </p>
          <div className="grid-2">
            <button className="btn btn--primary btn--sm" onClick={resumeInterrupted}>Resume</button>
            <button className="btn btn--ghost btn--sm" onClick={async () => { await clearActiveRun(); setRestorable(null); }}>Discard</button>
          </div>
        </section>
      )}

      <section className="holo holo--hud stack">
        <span className="label">Mission</span>
        {mission ? (
          <div className="row" style={{ alignItems: "flex-start" }}>
            <div className="today-card__icon"><KindIcon kind={mission.kind} size={26} /></div>
            <div className="grow">
              <h2>{mission.title}</h2>
              <p className="small dim">{KIND_LABEL[mission.kind]} · {missionTarget(mission, units)}</p>
            </div>
          </div>
        ) : (
          <div><h2>Free flight</h2><p className="small dim">An unplanned run. Still earns XP.</p></div>
        )}
        {mission && <p className="small">{mission.instructions}</p>}
        <select className="select" value={missionId ?? ""} onChange={(e) => setMissionId(e.target.value || null)} aria-label="Choose mission">
          <option value="">Free flight (no mission)</option>
          {mission && !options.some((o) => o.id === mission.id) && <option value={mission.id}>{mission.title}</option>}
          {options.map((o) => <option key={o.id} value={o.id}>{o.title} · {missionTarget(o, units)}</option>)}
        </select>
      </section>

      <section className={`holo holo--flat row gps-status gps-status--${gps.status}`}>
        <Icon name="gps" />
        <p className="small grow">{gpsText}</p>
      </section>

      <label className="toggle-row holo holo--flat">
        <div className="row"><Icon name={voice ? "volume" : "mute"} /> <b>Voice cues</b></div>
        <input type="checkbox" className="toggle" checked={voice} onChange={(e) => {
          setVoiceState(e.target.checked);
          writePref("rebelrun-voice", e.target.checked);
        }} />
      </label>

      <label className="toggle-row holo holo--flat">
        <div className="row"><Icon name="user" /> <div><b>Voice crew</b><p className="tiny dim">{ally.name}{boss ? ` and ${boss.name}` : ""} talk during the run</p></div></div>
        <input type="checkbox" className="toggle" checked={crewOn} disabled={!voice} onChange={(e) => {
          setCrewState(e.target.checked);
          writePref("rebelrun-crew", e.target.checked);
        }} />
      </label>

      <SoundtrackRow status={spotify.data} slot={slot} />

      {isIOS() && (
        <p className="tiny faint">
          <Icon name="info" size={12} className="inline-icon" /> Keep Rebel Run open on screen while running — iPhone pauses web apps when locked.
          {wakeLockSupported() ? " The screen will stay awake automatically." : " Set Auto-Lock to Never during runs (Settings › Display & Brightness)."}
          {" "}Prefer your Apple Watch? Record there and import the GPX afterwards.
        </p>
      )}

      <button className="ignite" onClick={begin} disabled={!!restorable}>
        <span className="ignite__ring" />
        <span className="ignite__label">Ignite</span>
      </button>
      <p className="center tiny faint">Countdown 3 · 2 · 1, then go.</p>
    </main>
  );
}
