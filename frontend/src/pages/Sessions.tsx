import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Link, useNavigate, useParams, useSearchParams } from "react-router";
import { errorMessage, NetworkError } from "../lib/api";
import { enqueue } from "../lib/offline";
import { useLogSession, useRoutine, useRoutines, useTrainingSessions } from "../lib/body";
import { swapSteps, useForge, useForgeRoutine, useSetLevel } from "../lib/forge";
import { CREW } from "../lib/crew";
import { beep, speak, unlockAudio } from "../lib/audio";
import { acquireWakeLock, releaseWakeLock } from "../lib/wakelock";
import { clock, shortDate, uuid } from "../lib/format";
import type { LadderRung, Pattern, Reward, RoutineInfo, RoutineStep } from "../lib/types";
import { RewardModal } from "../components/Cinematics";
import { Icon } from "../components/Icon";
import { LevelPips } from "../components/Forge";
import { Portrait } from "../components/Portrait";
import { ErrorPanel, Loading, PageTitle, TopBar, useToast } from "../components/ui";

/* ------------------------------------------------------------------ catalog */

export function Sessions() {
  const q = useRoutines();
  const history = useTrainingSessions();
  if (q.isLoading) return <Loading />;
  if (q.error || !q.data) return <ErrorPanel message={errorMessage(q.error)} onRetry={() => q.refetch()} />;
  const strength = q.data.routines.filter((r) => r.kind === "strength");
  const mobility = q.data.routines.filter((r) => r.kind === "mobility");
  const counts = history.data?.counts;
  return (
    <main className="page">
      <TopBar back />
      <PageTitle kicker="Training bay" title="Strength & mobility">
        <p className="dim">
          Bodyweight only, no equipment. Strength twice a week keeps the hull together for 42 km; mobility helps on rest days and after runs.
        </p>
      </PageTitle>
      {counts && (
        <div className="grid-2">
          <section className="holo holo--flat stat"><span className="stat__value">{counts.strength}</span><span className="stat__label">strength sessions · level {q.data.level}</span></section>
          <section className="holo holo--flat stat"><span className="stat__value">{counts.mobility}</span><span className="stat__label">mobility sessions</span></section>
        </div>
      )}
      <h2>Droid maintenance</h2>
      {strength.map((r) => <RoutineCard key={r.code} r={r} />)}
      <h2>Mobility</h2>
      {mobility.map((r) => <RoutineCard key={r.code} r={r} />)}
      {!!history.data?.sessions.length && (
        <section className="holo stack">
          <span className="label">Recent sessions</span>
          <ul className="plain-list">
            {history.data.sessions.slice(0, 8).map((s) => (
              <li key={s.id} className="row row--between small">
                <span>{shortDate(s.local_date)} · {s.routine_name}{s.kind === "strength" ? ` (L${s.level})` : ""}</span>
                <span className="dim">{clock(s.duration_sec)}</span>
              </li>
            ))}
          </ul>
        </section>
      )}
    </main>
  );
}

function RoutineCard({ r }: { r: RoutineInfo }) {
  const leader = CREW[r.leader] ?? CREW.bx42;
  return (
    <section className="holo stack">
      <div className="row" style={{ alignItems: "flex-start" }}>
        <Portrait c={leader} size={44} />
        <div className="grow">
          <div className="row row--between"><b>{r.name}</b><span className="small dim">{r.minutes} min{r.level ? ` · L${r.level}` : ""}</span></div>
          <p className="small dim">{r.summary}</p>
        </div>
      </div>
      <details>
        <summary className="small">Exercises</summary>
        <ul className="small dim bullet-list">{r.exercises.map((e) => <li key={e.code}><b>{e.name}</b>: {e.cue}</li>)}</ul>
      </details>
      <Link className="btn btn--primary btn--block" to={`/sessions/${r.code}${r.level ? `?level=${r.level}` : ""}`}>
        <Icon name="play" size={18} /> Start
      </Link>
    </section>
  );
}

/* ------------------------------------------------------------------ guided player */

const SIDE = { left: "left side", right: "right side" } as const;

function cueText(s: RoutineStep): string {
  if (s.type === "rest") return "Rest.";
  if (s.type === "transition") return `${s.name.replace("Next: ", "Next, ")}${s.side ? `, ${SIDE[s.side]}` : ""}.`;
  return `${s.name}${s.side ? `, ${SIDE[s.side]}` : ""}. ${s.cue}`;
}

export function SessionPlayer() {
  const { code = "" } = useParams();
  const [params] = useSearchParams();
  const level = params.get("level") ? Number(params.get("level")) : null;
  const workoutId = params.get("workout");
  const q = useRoutine(code, level);
  if (q.isLoading) return <Loading />;
  if (q.error || !q.data) return <ErrorPanel message={errorMessage(q.error)} onRetry={() => q.refetch()} />;
  return <Player routine={q.data.routine} steps={q.data.steps} workoutId={workoutId} />;
}

type Ladders = Partial<Record<Pattern, LadderRung[]>>;

/** A Forge session: same guided player, plus easier/harder swaps that stick for next time. */
export function ForgeSessionPlayer() {
  const { code = "" } = useParams();
  const [params] = useSearchParams();
  const workoutId = params.get("workout");
  const q = useForgeRoutine(code, workoutId);
  const forge = useForge();
  const setLevel = useSetLevel();
  const bases = useRef<Partial<Record<Pattern, number>>>({});
  const ladders = useMemo<Ladders>(() => {
    const out: Ladders = {};
    for (const lv of forge.data?.levels ?? []) {
      out[lv.pattern] = lv.ladder;
      bases.current[lv.pattern] ??= lv.level;
    }
    return out;
  }, [forge.data]);
  if (q.isLoading || forge.isLoading) return <Loading />;
  if (q.error || !q.data) return <ErrorPanel message={errorMessage(q.error)} onRetry={() => q.refetch()} />;
  const onLevel = (pattern: Pattern, delta: number) => {
    const base = bases.current[pattern];
    if (base == null) return;
    const level = Math.min(6, Math.max(1, base + delta));
    if (level === base) return;
    bases.current[pattern] = level;
    setLevel.mutate({ pattern, level });
  };
  return <Player routine={q.data.routine} steps={q.data.steps} workoutId={workoutId} ladders={ladders} onLevel={onLevel} />;
}

function Player({ routine, steps: initialSteps, workoutId, ladders, onLevel }: {
  routine: RoutineInfo; steps: RoutineStep[]; workoutId: string | null;
  ladders?: Ladders; onLevel?: (pattern: Pattern, delta: number) => void;
}) {
  const nav = useNavigate();
  const toast = useToast();
  const log = useLogSession();
  const forge = routine.program === "forge";
  const leader = CREW[routine.leader] ?? CREW.bx42;
  const [steps, setSteps] = useState(initialSteps);
  const total = useMemo(() => steps.reduce((n, s) => n + s.seconds, 0), [steps]);
  const [stage, setStage] = useState<"ready" | "running" | "paused" | "done">("ready");
  const [index, setIndex] = useState(0);
  const [left, setLeft] = useState(steps[0]?.seconds ?? 0);
  const [rpe, setRpe] = useState<number | null>(null);
  const [reward, setReward] = useState<Reward | null>(null);
  const startedAt = useRef<number>(0);
  const stepEnd = useRef<number>(0);
  const pausedLeft = useRef<number>(0);
  const lastBeep = useRef<number>(-1);
  const indexRef = useRef(0);
  const [endedAt, setEndedAt] = useState<number | null>(null);
  const clientId = useRef(uuid());

  const finish = useCallback(() => {
    setEndedAt(Date.now());
    setStage("done");
  }, []);

  const enterStep = useCallback((i: number) => {
    const s = steps[i];
    indexRef.current = i;
    setIndex(i);
    setLeft(s.seconds);
    stepEnd.current = Date.now() + s.seconds * 1000;
    lastBeep.current = -1;
    speak(cueText(s), leader.voice);
  }, [steps, leader.voice]);

  useEffect(() => {
    if (stage !== "running") return;
    const t = window.setInterval(() => {
      const remaining = Math.max(0, Math.ceil((stepEnd.current - Date.now()) / 1000));
      setLeft(remaining);
      if (remaining <= 3 && remaining > 0 && lastBeep.current !== remaining) {
        lastBeep.current = remaining;
        beep(remaining === 1 ? 990 : 660, 110, 0.2);
        navigator.vibrate?.(40);
      }
      if (remaining === 0) {
        const i = indexRef.current;
        if (i + 1 >= steps.length) {
          finish();
          speak(`Session complete. ${forge ? "That's another one forged." : routine.kind === "strength" ? "Hull reinforced." : "Nicely done."}`, leader.voice);
        } else {
          enterStep(i + 1);
        }
      }
    }, 250);
    return () => window.clearInterval(t);
  }, [stage, steps.length, enterStep, finish, routine.kind, leader.voice, forge]);

  useEffect(() => {
    if (stage === "running") void acquireWakeLock();
    else releaseWakeLock();
    return () => releaseWakeLock();
  }, [stage]);

  function start() {
    unlockAudio();
    startedAt.current = Date.now();
    setStage("running");
    enterStep(0);
  }
  function pause() {
    pausedLeft.current = Math.max(0, stepEnd.current - Date.now());
    setStage("paused");
  }
  function resume() {
    stepEnd.current = Date.now() + pausedLeft.current;
    setStage("running");
  }
  function skip() {
    if (index + 1 >= steps.length) finish();
    else enterStep(index + 1);
  }
  function swap(delta: 1 | -1) {
    const cur = steps[index];
    const ladder = cur?.pattern ? ladders?.[cur.pattern] : undefined;
    if (!cur || cur.type !== "work" || !cur.pattern || !ladder) return;
    const next = swapSteps(steps, index, cur.pattern, delta, ladder);
    setSteps(next);
    speak(`${delta < 0 ? "Easier" : "Harder"}: ${next[index].name}.`, leader.voice);
    onLevel?.(cur.pattern, delta);
  }
  const elapsed = stage === "ready" ? 0 : Math.round(((endedAt ?? Date.now()) - startedAt.current) / 1000);

  async function save() {
    const duration = Math.max(60, Math.min(elapsed, 3 * 3600));
    const body = {
      client_id: clientId.current, routine: routine.code, level: routine.level ?? 1,
      started_at: new Date(startedAt.current).toISOString(), duration_sec: duration, rpe,
      ...(workoutId ? { workout_id: workoutId } : {}),
    };
    try {
      const r = await log.mutateAsync(body);
      if (r.reward && (r.reward.xp_gained > 0 || r.reward.unlocked.length)) setReward(r.reward);
      else { toast("Session logged."); nav(-1); }
    } catch (e) {
      if (e instanceof NetworkError) {
        await enqueue("session", body);
        toast("Offline — session saved on this device. It syncs when you're back in range.");
        nav(-1);
      } else toast(errorMessage(e), "error");
    }
  }

  const step = steps[index];
  const next = steps[index + 1];
  const doneSec = steps.slice(0, index).reduce((n, s) => n + s.seconds, 0) + (step ? step.seconds - left : 0);

  if (stage === "ready" && forge) {
    return (
      <main className="page">
        <TopBar back />
        <PageTitle kicker={`The Forge · block week ${routine.block_week ?? 1} of 4`} title={routine.name}>
          <p className="dim">{routine.summary}</p>
        </PageTitle>
        <div className="grid-3">
          <section className="holo holo--flat stat"><span className="stat__value">{Math.round(total / 60)}<small>min</small></span><span className="stat__label">total</span></section>
          <section className="holo holo--flat stat"><span className="stat__value">{routine.rounds}</span><span className="stat__label">rounds</span></section>
          <section className="holo holo--flat stat"><span className="stat__value">{routine.work_sec}/{routine.rest_sec}</span><span className="stat__label">sec on / off</span></section>
        </div>
        <section className="holo stack">
          <span className="label">Each round</span>
          <ol className="move-list">
            {(routine.moves ?? []).map((mv, i) => (
              <li key={`${mv.pattern}-${i}`} className="row row--between">
                <span className="grow"><b>{mv.name}</b><span className="tiny dim" style={{ display: "block" }}>{mv.cue}</span></span>
                <LevelPips level={mv.level} />
              </li>
            ))}
          </ol>
          <p className="small dim">Three-minute warm-up first, a short stretch at the end. Too easy or too hard? Tap <b>Easier</b> or <b>Harder</b> during a move; the change sticks for your next session.</p>
        </section>
        <section className="holo row" style={{ alignItems: "flex-start" }}>
          <Portrait c={leader} size={52} />
          <p className="grow small">{leader.name} calls each move. Keep the phone where you can hear it; the screen stays awake. Low-impact by default; stop if anything hurts sharply.</p>
        </section>
        <button className="btn btn--primary btn--block" onClick={start}><Icon name="play" /> Begin</button>
      </main>
    );
  }

  if (stage === "ready") {
    return (
      <main className="page">
        <TopBar back />
        <PageTitle kicker={routine.kind === "strength" ? `Droid maintenance · level ${routine.level}` : "Mobility"} title={routine.name}>
          <p className="dim">{routine.summary} About {routine.minutes} minutes.</p>
        </PageTitle>
        <section className="holo row" style={{ alignItems: "flex-start" }}>
          <Portrait c={leader} size={52} />
          <p className="grow small">{leader.name} will call each move. Keep your phone where you can hear it; the screen stays awake.</p>
        </section>
        <section className="holo stack">
          <span className="label">Exercises</span>
          <ol className="small bullet-list">{routine.exercises.map((e) => <li key={e.code}><b>{e.name}</b>: <span className="dim">{e.cue}</span></li>)}</ol>
          <p className="small dim">Stop if anything hurts sharply. Easier versions are fine: knees down, smaller range, slower tempo.</p>
        </section>
        <button className="btn btn--primary btn--block" onClick={start}><Icon name="play" /> Begin</button>
      </main>
    );
  }

  if (stage === "done") {
    return (
      <main className="page">
        <PageTitle kicker="Session complete" title={routine.name}>
          <p className="dim">{clock(elapsed)} · {forge ? "forged" : routine.kind === "strength" ? "hull reinforced" : "systems loosened"}.</p>
        </PageTitle>
        <div className="field">
          <span>How hard did it feel? (optional)</span>
          <div className="rpe-grid" role="radiogroup" aria-label="Effort (RPE)">
            {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
              <button key={n} type="button" role="radio" aria-checked={rpe === n} className={`rpe rpe--${n}`} onClick={() => setRpe(n)}>{n}</button>
            ))}
          </div>
        </div>
        <button className="btn btn--primary btn--block" disabled={log.isPending || elapsed < 60} onClick={save}>
          <Icon name="check" /> {log.isPending ? "Saving…" : "Save to logbook"}
        </button>
        {elapsed < 60 && <p className="small dim">Sessions shorter than a minute aren't logged.</p>}
        <button className="linkish small" onClick={() => nav(-1)}>Discard</button>
        <RewardModal reward={reward} title="Session complete" onClose={() => { setReward(null); nav(-1); }} />
      </main>
    );
  }

  const frac = step.seconds ? 1 - left / step.seconds : 1;
  const STEP_LABEL: Record<RoutineStep["type"], string> = {
    rest: "Rest", transition: "Get ready", work: "Work", hold: "Hold", warmup: "Warm-up", cooldown: "Cool-down",
  };
  const canSwap = forge && step.type === "work" && !!step.pattern && !!ladders?.[step.pattern];
  return (
    <main className="page session-player">
      <div className="row row--between">
        <span className="label">{routine.name}{step.rounds > 1 && step.round > 0 && step.type !== "cooldown" ? ` · round ${step.round}/${step.rounds}` : ""}</span>
        <button className="linkish small" onClick={finish}>End</button>
      </div>
      <div className="session-progress" aria-hidden><i style={{ width: `${Math.min(100, (doneSec / total) * 100)}%` }} /></div>
      <section className={`holo holo--hud stack center session-step session-step--${step.type}`}>
        <span className="label">{STEP_LABEL[step.type]}{forge && step.type === "work" && step.level ? ` · level ${step.level}` : ""}</span>
        <h1>{step.type === "transition" ? step.name.replace("Next: ", "") : step.name}{step.side ? <span className="dim"> · {step.side}</span> : null}</h1>
        <svg className="session-ring" viewBox="0 0 120 120" role="img" aria-label={`${left} seconds left`}>
          <circle cx="60" cy="60" r="52" className="session-ring__bg" />
          <circle cx="60" cy="60" r="52" className="session-ring__fg" strokeDasharray={`${(frac * 326.7).toFixed(1)} 326.7`} transform="rotate(-90 60 60)" />
          <text x="60" y="70" textAnchor="middle" className="session-ring__text">{left}</text>
        </svg>
        <p className="small">{step.cue}</p>
        {canSwap && <LevelPips level={step.level ?? 1} />}
      </section>
      {canSwap && (
        <div className="grid-2">
          <button className="btn btn--ghost btn--sm" disabled={!step.easier} onClick={() => swap(-1)}
            aria-label={step.easier ? `Easier: ${step.easier.name}` : "Already the easiest version"}>
            <Icon name="minus" size={16} /> Easier
          </button>
          <button className="btn btn--ghost btn--sm" disabled={!step.harder} onClick={() => swap(1)}
            aria-label={step.harder ? `Harder: ${step.harder.name}` : "Already the hardest version"}>
            <Icon name="plus" size={16} /> Harder
          </button>
        </div>
      )}
      {next && <p className="small dim center">Next: {next.type === "rest" ? "rest" : next.name.replace("Next: ", "")}{next.side ? ` (${next.side})` : ""}</p>}
      <div className="grid-2">
        {stage === "running"
          ? <button className="btn btn--ghost" onClick={pause}><Icon name="pause" /> Pause</button>
          : <button className="btn btn--primary" onClick={resume}><Icon name="play" /> Resume</button>}
        <button className="btn btn--ghost" onClick={skip}><Icon name="skip" /> Skip</button>
      </div>
    </main>
  );
}
