/** The monthly fitness trial: push-ups, 60-second squats, plank hold and a 3-minute step test. */
import { useEffect, useRef, useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router";
import { errorMessage, NetworkError } from "../lib/api";
import { enqueue } from "../lib/offline";
import { beep, speak, unlockAudio } from "../lib/audio";
import { CREW } from "../lib/crew";
import { defaultVariant, useForge, useLogTrial } from "../lib/forge";
import { clock, uuid } from "../lib/format";
import { acquireWakeLock, releaseWakeLock } from "../lib/wakelock";
import type { ForgeState, PushupVariant, TrialProtocolStep, TrialResult } from "../lib/types";
import { RewardModal } from "../components/Cinematics";
import { LevelPips } from "../components/Forge";
import { Icon } from "../components/Icon";
import { Portrait } from "../components/Portrait";
import { ErrorPanel, Loading, PageTitle, Segmented, TopBar, useToast } from "../components/ui";

const VARIANT_LABEL: Record<PushupVariant, string> = { wall: "Wall", incline: "Incline", knee: "Knee", full: "Full" };

/** Countdown (seconds given) or stopwatch (seconds null). Calls onEnd when a countdown reaches zero. */
function useTimer(seconds: number | null, onEnd?: () => void) {
  const [running, setRunning] = useState(false);
  const [value, setValue] = useState(seconds ?? 0);
  const startAt = useRef(0);
  const lastBeep = useRef(-1);
  const endCb = useRef(onEnd);
  useEffect(() => { endCb.current = onEnd; });
  useEffect(() => {
    if (!running) return;
    const t = window.setInterval(() => {
      const el = (Date.now() - startAt.current) / 1000;
      if (seconds == null) { setValue(Math.floor(el)); return; }
      const rem = Math.max(0, Math.ceil(seconds - el));
      setValue(rem);
      if (rem <= 3 && rem > 0 && lastBeep.current !== rem) {
        lastBeep.current = rem;
        beep(660, 110, 0.2);
      }
      if (rem === 0) {
        setRunning(false);
        beep(990, 260, 0.25);
        navigator.vibrate?.(120);
        endCb.current?.();
      }
    }, 200);
    return () => window.clearInterval(t);
  }, [running, seconds]);
  return {
    running, value,
    start: () => { startAt.current = Date.now(); lastBeep.current = -1; setValue(seconds ?? 0); setRunning(true); },
    stop: () => { setRunning(false); return Math.floor((Date.now() - startAt.current) / 1000); },
  };
}

function Ring({ value, total, label }: { value: number; total: number | null; label: string }) {
  const frac = total ? 1 - value / total : 0;
  return (
    <svg className="session-ring" viewBox="0 0 120 120" role="img" aria-label={label}>
      <circle cx="60" cy="60" r="52" className="session-ring__bg" />
      {total ? <circle cx="60" cy="60" r="52" className="session-ring__fg" strokeDasharray={`${(frac * 326.7).toFixed(1)} 326.7`} transform="rotate(-90 60 60)" /> : null}
      <text x="60" y="70" textAnchor="middle" className="session-ring__text">{total ? value : clock(value)}</text>
    </svg>
  );
}

function Counter({ value, onChange, max, label }: { value: number; onChange: (n: number) => void; max: number; label: string }) {
  return (
    <div className="stack center">
      <button type="button" className="tap-counter" aria-label={`${label}: ${value}. Tap to add one.`}
        onClick={() => { onChange(Math.min(max, value + 1)); navigator.vibrate?.(15); }}>
        <span className="tap-counter__value">{value}</span>
        <span className="tiny dim">tap for each rep</span>
      </button>
      <div className="row" style={{ justifyContent: "center" }}>
        <button type="button" className="btn btn--ghost btn--sm" onClick={() => onChange(Math.max(0, value - 1))} aria-label={`${label}: minus one`}><Icon name="minus" size={16} /></button>
        <input className="input input--num" type="number" inputMode="numeric" min={0} max={max} value={value} aria-label={label}
          onChange={(e) => onChange(Math.max(0, Math.min(max, Math.round(Number(e.target.value) || 0))))} />
        <button type="button" className="btn btn--ghost btn--sm" onClick={() => onChange(Math.min(max, value + 1))} aria-label={`${label}: plus one`}><Icon name="plus" size={16} /></button>
      </div>
    </div>
  );
}

type Results = { pushups: number; squats: number; plank: number; beats: string; stepSkipped: boolean };

function StepView({ step, variant, bpm, results, set, onNext, onSkipStepTest }: {
  step: TrialProtocolStep; variant: PushupVariant; bpm: number; results: Results;
  set: (patch: Partial<Results>) => void; onNext: () => void; onSkipStepTest: () => void;
}) {
  const voice = CREW.brakka.voice;
  const timed = step.type !== "test" || step.test === "squats" || step.test === "step" || step.test === "pulse";
  const [finished, setFinished] = useState(false);
  const timer = useTimer(timed ? step.seconds : null, () => {
    setFinished(true);
    if (step.type !== "test" || step.test === "step") onNext();
    else speak("Time.", voice);
  });
  const autoStart = step.type !== "test";

  useEffect(() => {
    speak(`${step.name}. ${step.test === "pushups" ? `${VARIANT_LABEL[variant]} push-ups. ` : ""}${step.cue}`, voice);
    if (autoStart) timer.start();
  }, []);

  // Step-test metronome: up, up, down, down.
  useEffect(() => {
    if (step.test !== "step" || !timer.running) return;
    let n = 0;
    const t = window.setInterval(() => { beep(n % 4 === 0 ? 990 : 720, 60, 0.18); n += 1; }, 60000 / bpm);
    return () => window.clearInterval(t);
  }, [step.test, timer.running, bpm]);

  const title = step.test === "pushups" ? `${VARIANT_LABEL[variant]} push-ups` : step.name;
  return (
    <section className={`holo holo--hud stack center session-step session-step--${step.type === "test" ? "work" : step.type}`}>
      <span className="label">{step.type === "test" ? "Test" : step.type === "rest" ? "Rest" : "Warm-up"}</span>
      <h1>{title}</h1>
      <p className="small">{step.cue}</p>

      {step.type !== "test" && (
        <>
          <Ring value={timer.value} total={step.seconds} label={`${timer.value} seconds left`} />
          <button className="btn btn--ghost" onClick={onNext}><Icon name="skip" /> {step.type === "rest" ? "I'm ready" : "Skip warm-up"}</button>
        </>
      )}

      {step.test === "pushups" && (
        <>
          <Counter label="Push-ups" value={results.pushups} max={200} onChange={(n) => set({ pushups: n })} />
          <button className="btn btn--primary btn--block" onClick={onNext}><Icon name="check" /> Done</button>
        </>
      )}

      {step.test === "squats" && (
        <>
          <Ring value={timer.value} total={60} label={`${timer.value} seconds left`} />
          {!timer.running && !finished && <button className="btn btn--primary btn--block" onClick={() => { unlockAudio(); timer.start(); speak("Go!", voice); }}><Icon name="play" /> Start 60 seconds</button>}
          {(timer.running || finished) && <Counter label="Squats" value={results.squats} max={120} onChange={(n) => set({ squats: n })} />}
          {finished && <button className="btn btn--primary btn--block" onClick={onNext}><Icon name="check" /> Next</button>}
        </>
      )}

      {step.test === "plank" && (
        <>
          <Ring value={timer.running ? timer.value : results.plank} total={null} label={`${timer.running ? timer.value : results.plank} seconds`} />
          {!timer.running && !finished && <button className="btn btn--primary btn--block" onClick={() => { unlockAudio(); timer.start(); speak("Hold.", voice); }}><Icon name="play" /> Start the hold</button>}
          {timer.running && <button className="btn btn--primary btn--block" onClick={() => { const s = timer.stop(); set({ plank: s }); setFinished(true); speak(`${s} seconds. Nice.`, voice); }}><Icon name="stop" /> Stop: form broke</button>}
          {finished && (
            <>
              <label className="row" style={{ justifyContent: "center" }}>
                <span className="small dim">Seconds held</span>
                <input className="input input--num" type="number" inputMode="numeric" min={0} max={1200} value={results.plank}
                  onChange={(e) => set({ plank: Math.max(0, Math.min(1200, Math.round(Number(e.target.value) || 0))) })} />
              </label>
              <button className="btn btn--primary btn--block" onClick={onNext}><Icon name="check" /> Next</button>
            </>
          )}
        </>
      )}

      {step.test === "step" && (
        <>
          <Ring value={timer.value} total={step.seconds} label={`${timer.value} seconds left`} />
          {!timer.running && (
            <>
              <button className="btn btn--primary btn--block" onClick={() => { unlockAudio(); timer.start(); }}><Icon name="play" /> Start the beat ({bpm} bpm)</button>
              <button className="linkish small" onClick={onSkipStepTest}>No step or stair here? Skip the step test</button>
            </>
          )}
          {timer.running && <p className="tiny dim">Up with one foot, up with the other, down, down: one move per beep.</p>}
        </>
      )}

      {step.test === "pulse" && (
        <>
          <Ring value={timer.value} total={15} label={`${timer.value} seconds left`} />
          {!timer.running && !finished && <button className="btn btn--primary btn--block" onClick={() => { timer.start(); speak("Count.", voice); }}><Icon name="heart" /> Found it: start 15 seconds</button>}
          {finished && (
            <>
              <label className="row" style={{ justifyContent: "center" }}>
                <span className="small dim">Beats counted</span>
                <input className="input input--num" type="number" inputMode="numeric" min={10} max={55} value={results.beats}
                  onChange={(e) => set({ beats: e.target.value })} />
              </label>
              {Number(results.beats) > 0 && <p className="small dim">That's {Number(results.beats) * 4} beats a minute.</p>}
              <button className="btn btn--primary btn--block" onClick={onNext}><Icon name="check" /> See results</button>
            </>
          )}
        </>
      )}
    </section>
  );
}

export function TrialPage() {
  const q = useForge();
  if (q.isLoading) return <Loading />;
  if (q.error || !q.data) return <ErrorPanel message={errorMessage(q.error)} onRetry={() => q.refetch()} />;
  return <Trial forge={q.data} />;
}

function Trial({ forge }: { forge: ForgeState }) {
  const nav = useNavigate();
  const toast = useToast();
  const [params] = useSearchParams();
  const workoutId = params.get("workout") ?? forge.next_trial?.id ?? null;
  const pushLevel = forge.levels.find((l) => l.pattern === "push")?.level ?? 2;
  const protocol = forge.trial_protocol.steps;
  const baseline = forge.trials.length === 0;
  const [variant, setVariant] = useState<PushupVariant>(defaultVariant(pushLevel));
  const [stage, setStage] = useState<"intro" | "test" | "review" | "done" | "queued">("intro");
  const [index, setIndex] = useState(0);
  const [results, setResults] = useState<Results>({ pushups: 0, squats: 0, plank: 0, beats: "", stepSkipped: false });
  const [result, setResult] = useState<TrialResult | null>(null);
  const [showReward, setShowReward] = useState(false);
  const startedAt = useRef(new Date());
  const clientId = useRef(uuid());
  const log = useLogTrial();
  const set = (patch: Partial<Results>) => setResults((r) => ({ ...r, ...patch }));

  useEffect(() => {
    if (stage === "test") void acquireWakeLock();
    else releaseWakeLock();
    return () => releaseWakeLock();
  }, [stage]);

  function next() {
    if (index + 1 >= protocol.length) setStage("review");
    else setIndex(index + 1);
  }

  const beats = Number(results.beats);
  const pulse = results.stepSkipped || !results.beats ? null : Math.round(beats * 4);
  const pulseOk = pulse == null || (pulse >= 40 && pulse <= 220);

  function save() {
    const body = {
      client_id: clientId.current, started_at: startedAt.current.toISOString(), pushup_variant: variant,
      pushups: results.pushups, squats: results.squats, plank_sec: results.plank, recovery_hr: pulse,
      ...(workoutId ? { workout_id: workoutId } : {}),
    };
    log.mutate(body, {
      onSuccess: (r) => {
        setResult(r);
        setStage("done");
        if (r.reward && (r.reward.xp_gained > 0 || r.reward.unlocked.length)) setShowReward(true);
        speak(r.trial.baseline ? "Baseline set. Now we build." : "Trial logged. Let's see what moved.", CREW.brakka.voice);
      },
      onError: (e) => {
        if (e instanceof NetworkError) {
          void enqueue("trial", body).then(() => setStage("queued"));
        } else toast(errorMessage(e), "error");
      },
    });
  }

  if (stage === "intro") {
    return (
      <main className="page">
        <TopBar back />
        <PageTitle kicker={baseline ? "Baseline trial" : "Monthly trial"} title="Fitness trial">
          <p className="dim">
            {baseline
              ? "Four quick tests that set your starting level for every movement. No pressure: an honest number is the best number."
              : "Same four tests as last time. Each movement can move one rung up (or down) on the ladder."}
          </p>
        </PageTitle>
        <section className="holo row" style={{ alignItems: "flex-start" }}>
          <Portrait c={CREW.brakka} size={52} />
          <p className="grow small">"Fifteen minutes, a clear patch of floor and a stair or sturdy step. I'll count you through it." <span className="dim">— {CREW.brakka.name}</span></p>
        </section>
        <section className="holo stack">
          <span className="label">The tests</span>
          <ol className="small bullet-list">
            <li><b>Push-ups</b>: <span className="dim">clean reps until your form breaks.</span></li>
            <li><b>Squats</b>: <span className="dim">as many as you can in 60 seconds.</span></li>
            <li><b>Plank</b>: <span className="dim">hold while your body stays in one line.</span></li>
            <li><b>Step test</b>: <span className="dim">3 minutes on a stair to a beat, then count your pulse for 15 seconds. Optional.</span></li>
          </ol>
        </section>
        <div className="field">
          <span>Push-up version</span>
          <Segmented label="Push-up version" value={variant} onChange={setVariant}
            options={(Object.keys(VARIANT_LABEL) as PushupVariant[]).map((v) => ({ value: v, label: VARIANT_LABEL[v] }))} />
          <span className="small dim">Pick the hardest version you can do at least 5 good reps of.</span>
        </div>
        <button className="btn btn--primary btn--block" onClick={() => { unlockAudio(); startedAt.current = new Date(); setStage("test"); setIndex(0); }}>
          <Icon name="play" /> Begin the trial
        </button>
        <button className="linkish small" onClick={() => setStage("review")}>Already did the tests? Enter results</button>
      </main>
    );
  }

  if (stage === "test") {
    const step = protocol[index];
    return (
      <main className="page session-player">
        <div className="row row--between">
          <span className="label">Fitness trial · {index + 1}/{protocol.length}</span>
          <button className="linkish small" onClick={() => setStage("review")}>End</button>
        </div>
        <div className="session-progress" aria-hidden><i style={{ width: `${(index / protocol.length) * 100}%` }} /></div>
        <StepView key={index} step={step} variant={variant} bpm={forge.trial_protocol.step_test_bpm} results={results} set={set} onNext={next}
          onSkipStepTest={() => { set({ stepSkipped: true, beats: "" }); setStage("review"); }} />
      </main>
    );
  }

  if (stage === "review") {
    const num = (v: string, max: number) => Math.max(0, Math.min(max, Math.round(Number(v) || 0)));
    return (
      <main className="page">
        <TopBar back />
        <PageTitle kicker="Fitness trial" title="Your results">
          <p className="dim">Check the numbers, then lock them in.</p>
        </PageTitle>
        <section className="holo stack">
          <div className="field">
            <span>Push-up version</span>
            <Segmented label="Push-up version" value={variant} onChange={setVariant}
              options={(Object.keys(VARIANT_LABEL) as PushupVariant[]).map((v) => ({ value: v, label: VARIANT_LABEL[v] }))} />
          </div>
          <div className="grid-2">
            <label className="field"><span>Push-ups</span>
              <input className="input" type="number" inputMode="numeric" min={0} max={200} value={results.pushups} onChange={(e) => set({ pushups: num(e.target.value, 200) })} /></label>
            <label className="field"><span>Squats in 60 s</span>
              <input className="input" type="number" inputMode="numeric" min={0} max={120} value={results.squats} onChange={(e) => set({ squats: num(e.target.value, 120) })} /></label>
            <label className="field"><span>Plank (seconds)</span>
              <input className="input" type="number" inputMode="numeric" min={0} max={1200} value={results.plank} onChange={(e) => set({ plank: num(e.target.value, 1200) })} /></label>
            <label className="field"><span>Pulse beats in 15 s</span>
              <input className="input" type="number" inputMode="numeric" min={10} max={55} placeholder="optional" value={results.stepSkipped ? "" : results.beats}
                onChange={(e) => set({ beats: e.target.value, stepSkipped: false })} /></label>
          </div>
          {pulse != null && <p className="small dim">Recovery pulse: {pulse} bpm{pulseOk ? "" : " — that looks off; count again or leave it empty."}</p>}
        </section>
        <button className="btn btn--primary btn--block" disabled={log.isPending || !pulseOk} onClick={save}>
          <Icon name="check" /> {log.isPending ? "Saving…" : "Save trial"}
        </button>
        <button className="linkish small" onClick={() => nav(-1)}>Discard</button>
      </main>
    );
  }

  if (stage === "queued") {
    return (
      <main className="page">
        <PageTitle kicker="Fitness trial" title="Saved on this device">
          <p className="dim">
            No signal right now. Your results are stored on this phone and upload as soon as you're back in range;
            your new levels appear then.
          </p>
        </PageTitle>
        <Link className="btn btn--primary btn--block" to="/forge"><Icon name="anvil" /> Back to the Forge</Link>
      </main>
    );
  }

  const changes = result?.changes ?? [];
  const moved = changes.filter((c) => c.after !== c.before);
  return (
    <main className="page">
      <PageTitle kicker={result?.trial.baseline ? "Baseline set" : "Trial complete"} title={result?.trial.baseline ? "Your starting levels" : moved.length ? "Levels updated" : "Levels holding"}>
        <p className="dim">
          {result?.trial.baseline
            ? "Every Forge session now uses these. Easier/harder swaps during a session also stick."
            : moved.length
              ? `${moved.length} movement${moved.length === 1 ? "" : "s"} moved. Next trial in about four weeks.`
              : "Same rungs as before. Keep stacking sessions; the next trial is in about four weeks."}
        </p>
      </PageTitle>
      <section className="holo stack">
        <ul className="level-changes">
          {changes.map((c) => (
            <li key={c.pattern} className={`row row--between${c.after !== c.before ? " is-moved" : ""}`}>
              <span className="grow">
                <span className="label">{c.name}</span>
                <b style={{ display: "block" }}>{c.exercise}</b>
              </span>
              {!result?.trial.baseline && c.after !== c.before && (
                <span className={`chip ${c.after > c.before ? "chip--ok" : "chip--warn"}`}>{c.after > c.before ? "▲" : "▼"} {c.before}→{c.after}</span>
              )}
              <LevelPips level={c.after} />
            </li>
          ))}
        </ul>
      </section>
      <Link className="btn btn--primary btn--block" to="/forge"><Icon name="anvil" /> Back to the Forge</Link>
      <RewardModal reward={showReward ? result?.reward ?? null : null} title={result?.trial.baseline ? "Baseline set" : "Trial complete"} onClose={() => setShowReward(false)} />
    </main>
  );
}
