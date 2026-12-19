/** The Forge: cards for the bodyweight program, movement levels and daily steps. */
import { useState } from "react";
import { Link } from "react-router";
import { CREW } from "../lib/crew";
import { errorMessage } from "../lib/api";
import { forgeSessionLink, steps as fmtSteps, useLogSteps, useStepsSettings } from "../lib/forge";
import { humanDuration, relativeDay, shortDate } from "../lib/format";
import type { ForgeLevel, Mission, RoutineInfo, StepsCard as StepsCardData, StepsState, TrialRecord } from "../lib/types";
import { Icon, KindIcon } from "./Icon";
import { Portrait } from "./Portrait";
import { Modal, useToast } from "./ui";

export function LevelPips({ level, max = 6, label }: { level: number; max?: number; label?: string }) {
  return (
    <span className="level-pips" role="img" aria-label={label ?? `Level ${level} of ${max}`}>
      {Array.from({ length: max }, (_, i) => <i key={i} className={i < level ? "on" : ""} />)}
    </span>
  );
}

/** A planned Forge session or trial, with the one button that matters. */
export function ForgeMissionCard({ m, routine, today, compact = false }: {
  m: Mission; routine?: RoutineInfo | null; today: string; compact?: boolean;
}) {
  const brakka = CREW.brakka;
  const trial = m.kind === "trial";
  const done = m.status === "done";
  const when = relativeDay(m.date, today);
  return (
    <section className={`holo stack forge-card${m.date === today && !done ? " holo--hud holo--accent" : ""}`}>
      <div className="row row--between">
        <span className="label">{trial ? "Fitness trial" : "Forge session"} · {when}</span>
        <span className="chip chip--gold">+{m.xp} XP</span>
      </div>
      <div className="row" style={{ alignItems: "flex-start" }}>
        {compact ? <div className="today-card__icon"><KindIcon kind={m.kind} size={26} /></div> : <Portrait c={brakka} size={48} />}
        <div className="grow">
          <h2 style={{ fontSize: compact ? "1.15rem" : undefined }}>{m.title}</h2>
          <p className="small dim">
            {trial
              ? "Push-ups, 60-second squats, a plank hold and a step test. About 15 minutes."
              : routine
                ? `${routine.minutes} min · ${routine.rounds} rounds · ${routine.work_sec}s on / ${routine.rest_sec}s off`
                : humanDuration(m.target_duration_sec ?? 1800)}
          </p>
        </div>
      </div>
      {!compact && routine?.moves && (
        <ul className="move-list">
          {routine.moves.map((mv, i) => (
            <li key={`${mv.pattern}-${i}`} className="row row--between small">
              <span>{mv.name}</span>
              <LevelPips level={mv.level} />
            </li>
          ))}
        </ul>
      )}
      {done ? (
        <span className="chip chip--ok"><Icon name="check" size={14} /> Done</span>
      ) : (
        <div className="row">
          <Link className="btn btn--primary grow" to={trial ? `/forge/trial?workout=${m.id}` : forgeSessionLink(m)}>
            <Icon name="play" size={18} /> {trial ? "Start trial" : "Start session"}
          </Link>
          <Link className="btn btn--ghost" to={`/missions/${m.id}`} aria-label="Mission details"><Icon name="info" /></Link>
        </div>
      )}
    </section>
  );
}

/** One movement pattern: current exercise, level pips, and the ladder to step up or down. */
export function LevelRow({ lv, onChange, busy }: { lv: ForgeLevel; onChange: (level: number) => void; busy: boolean }) {
  const [open, setOpen] = useState(false);
  return (
    <li className="level-row">
      <div className="row">
        <button className="grow level-row__main" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
          <span className="label">{lv.name}</span>
          <b>{lv.exercise.name}</b>
        </button>
        <LevelPips level={lv.level} label={`${lv.name}: level ${lv.level} of 6`} />
        <div className="row" style={{ gap: 4 }}>
          <button className="btn btn--icon btn--ghost btn--sm" disabled={busy || lv.level <= 1} aria-label={`Easier ${lv.name.toLowerCase()} exercise`}
            onClick={() => onChange(lv.level - 1)}><Icon name="minus" size={16} /></button>
          <button className="btn btn--icon btn--ghost btn--sm" disabled={busy || lv.level >= 6} aria-label={`Harder ${lv.name.toLowerCase()} exercise`}
            onClick={() => onChange(lv.level + 1)}><Icon name="plus" size={16} /></button>
        </div>
      </div>
      {open && (
        <ol className="ladder">
          {lv.ladder.map((r) => (
            <li key={r.level} className={r.level === lv.level ? "is-current" : r.level < lv.level ? "is-done" : ""}>
              <span className="num">{r.level}</span>
              <div className="grow">
                <b>{r.name}</b>{r.per_side ? <span className="tiny dim"> · each side</span> : null}{r.jump ? <span className="tiny gold"> · jumping</span> : null}
                <p className="tiny dim">{r.cue}</p>
              </div>
            </li>
          ))}
        </ol>
      )}
    </li>
  );
}

/* ------------------------------------------------------------------ trials */

const PUSH_LABEL: Record<string, string> = { wall: "wall", incline: "incline", knee: "knee", full: "full" };

export function TrialHistory({ trials }: { trials: TrialRecord[] }) {
  if (!trials.length) return <p className="small dim">No trials yet. Your first one sets your starting levels.</p>;
  const [latest, prev] = trials;
  const delta = (a: number, b: number | undefined, unit = "") =>
    b === undefined || a === b ? null : <span className={a > b ? "ok-text" : "dim"}> ({a > b ? "+" : ""}{a - b}{unit})</span>;
  const sameVariant = prev && prev.pushup_variant === latest.pushup_variant;
  return (
    <div className="stack">
      <div className="grid-2 trial-stats">
        <div className="stat"><span className="stat__value">{latest.pushups}{sameVariant ? delta(latest.pushups, prev?.pushups) : null}</span><span className="stat__label">{PUSH_LABEL[latest.pushup_variant]} push-ups</span></div>
        <div className="stat"><span className="stat__value">{latest.squats}{delta(latest.squats, prev?.squats)}</span><span className="stat__label">squats in 60 s</span></div>
        <div className="stat"><span className="stat__value">{latest.plank_sec}s{delta(latest.plank_sec, prev?.plank_sec, "s")}</span><span className="stat__label">plank hold</span></div>
        <div className="stat"><span className="stat__value">{latest.recovery_hr ?? "—"}</span><span className="stat__label">pulse after step test{latest.recovery_hr && prev?.recovery_hr ? ` (was ${prev.recovery_hr})` : ""}</span></div>
      </div>
      <p className="tiny dim">Latest: {shortDate(latest.date)}{latest.baseline ? " · baseline" : ""}. A lower pulse after the step test means a fitter heart.</p>
      {trials.length > 1 && (
        <details>
          <summary className="small">All trials</summary>
          <table className="trial-table small">
            <thead><tr><th>Date</th><th>Push-ups</th><th>Squats</th><th>Plank</th><th>Pulse</th></tr></thead>
            <tbody>
              {trials.map((t) => (
                <tr key={t.id}><td>{shortDate(t.date)}</td><td>{t.pushups} {PUSH_LABEL[t.pushup_variant]}</td><td>{t.squats}</td><td>{t.plank_sec}s</td><td>{t.recovery_hr ?? "—"}</td></tr>
              ))}
            </tbody>
          </table>
        </details>
      )}
    </div>
  );
}

/* ------------------------------------------------------------------ daily steps */

function StepsRing({ steps, goal, size = 64 }: { steps: number | null; goal: number | null; size?: number }) {
  const frac = steps && goal ? Math.min(1, steps / goal) : 0;
  const c = 2 * Math.PI * 26;
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" role="img" aria-label={goal ? `${steps ?? 0} of ${goal} steps` : `${steps ?? 0} steps`}>
      <circle cx="32" cy="32" r="26" className="steps-ring__bg" />
      <circle cx="32" cy="32" r="26" className={`steps-ring__fg${frac >= 1 ? " is-hit" : ""}`} strokeDasharray={`${(frac * c).toFixed(1)} ${c.toFixed(1)}`} transform="rotate(-90 32 32)" />
      <g transform="translate(20 20)" className={frac >= 1 ? "gold" : "blade-text"}><Icon name="steps" size={24} /></g>
    </svg>
  );
}

function LogStepsForm({ date, initial, onDone }: { date: string; initial: number | null; onDone?: () => void }) {
  const [value, setValue] = useState(initial ? String(initial) : "");
  const log = useLogSteps();
  const toast = useToast();
  const n = Number(value);
  return (
    <form className="row" onSubmit={(e) => {
      e.preventDefault();
      log.mutate({ date, steps: Math.round(n) }, {
        onSuccess: (r) => { toast(r.reward?.xp_gained ? `Steps saved. +${r.reward.xp_gained} XP` : "Steps saved."); onDone?.(); },
        onError: (err) => toast(errorMessage(err), "error"),
      });
    }}>
      <input className="input grow" inputMode="numeric" type="number" min={0} max={150000} placeholder="Steps today" aria-label="Steps"
        value={value} onChange={(e) => setValue(e.target.value)} />
      <button className="btn btn--primary" disabled={log.isPending || !value || !(n >= 0)}>Save</button>
    </form>
  );
}

/** Compact steps summary for the command deck. */
export function StepsCard({ s, today }: { s: StepsCardData | null; today: string }) {
  const [editing, setEditing] = useState(false);
  const t = s?.today;
  return (
    <section className="holo stack">
      <div className="row row--between">
        <span className="label">Daily steps</span>
        <Link to="/forge#steps" className="small row" style={{ gap: 2, whiteSpace: "nowrap" }}>Details <Icon name="chevronRight" size={14} /></Link>
      </div>
      <div className="row">
        <StepsRing steps={t?.steps ?? null} goal={t?.goal ?? s?.goal ?? null} />
        <div className="grow">
          <b className="body-big">{fmtSteps(t?.steps ?? null)}</b>
          <div className="small dim">
            {s?.goal ? `of ${s.goal.toLocaleString()} goal` : "Log a few days and your goal will set itself."}
            {s && s.streak.current > 1 ? ` · ${s.streak.current}-day streak` : ""}
          </div>
        </div>
        {!editing && <button className="btn btn--ghost btn--sm" onClick={() => setEditing(true)}>{t?.steps != null ? "Edit" : "Log"}</button>}
      </div>
      {editing && <LogStepsForm date={today} initial={t?.steps ?? null} onDone={() => setEditing(false)} />}
      <p className="tiny dim">The iPhone app fills this in from Apple Health automatically.</p>
    </section>
  );
}

/** Full steps panel: last two weeks, goal settings and manual logging. */
export function StepsPanel({ s }: { s: StepsState }) {
  const settings = useStepsSettings();
  const toast = useToast();
  const [goalOpen, setGoalOpen] = useState(false);
  const [goal, setGoal] = useState(String(s.goal ?? 7000));
  const days = s.days.slice(-14);
  const max = Math.max(s.goal ?? 0, ...days.map((d) => d.steps), 1);
  return (
    <section className="holo stack" id="steps">
      <div className="row row--between">
        <span className="label">Daily steps</span>
        <span className="small dim">{s.auto ? "Auto goal" : "Fixed goal"}{s.goal ? ` · ${s.goal.toLocaleString()}` : ""}</span>
      </div>
      <div className="row">
        <StepsRing steps={s.today.steps} goal={s.today.goal} size={72} />
        <div className="grow">
          <b className="body-big">{fmtSteps(s.today.steps)}</b>
          <div className="small dim">today{s.today.goal ? ` · goal ${s.today.goal.toLocaleString()}` : ""}</div>
        </div>
        <div className="stack stack--sm" style={{ alignItems: "flex-end", gap: 2 }}>
          <span className="small"><Icon name="flame" size={14} /> {s.streak.current} day{s.streak.current === 1 ? "" : "s"}</span>
          <span className="tiny dim">best {s.streak.best}</span>
        </div>
      </div>
      <LogStepsForm date={s.today.date} initial={s.today.steps} />
      {days.length > 0 && (
        <div className="steps-bars" role="img" aria-label="Steps over the last two weeks">
          {days.map((d) => (
            <div key={d.date} className="steps-bars__col" title={`${shortDate(d.date)}: ${d.steps.toLocaleString()}`}>
              <i className={d.hit ? "is-hit" : ""} style={{ height: `${Math.max(4, (d.steps / max) * 100)}%` }} />
            </div>
          ))}
          {s.goal && <span className="steps-bars__goal" style={{ bottom: `${(s.goal / max) * 100}%` }} />}
        </div>
      )}
      <div className="grid-3">
        <div className="stat"><span className="stat__value">{s.week.total.toLocaleString()}</span><span className="stat__label">this week</span></div>
        <div className="stat"><span className="stat__value">{s.week.hits}</span><span className="stat__label">goal days</span></div>
        <div className="stat"><span className="stat__value">{fmtSteps(s.average_7)}</span><span className="stat__label">7-day avg</span></div>
      </div>
      <p className="small dim">
        {s.auto
          ? `The goal starts just above what you already walk and moves by 500 each week: up after five goal days, down if the week was rough.${s.next_review ? ` Next review ${shortDate(s.next_review)}.` : ""}`
          : "You've set the goal by hand; it stays put until you change it."} Goal days earn 5 XP (five a week).
      </p>
      <div className="row">
        <button className="btn btn--ghost btn--sm" onClick={() => setGoalOpen(true)}>Set my own goal</button>
        {!s.auto && (
          <button className="btn btn--ghost btn--sm" disabled={settings.isPending}
            onClick={() => settings.mutate({ auto: true }, { onSuccess: () => toast("Auto goal on."), onError: (e) => toast(errorMessage(e), "error") })}>
            Use the auto goal
          </button>
        )}
      </div>
      <Modal open={goalOpen} onClose={() => setGoalOpen(false)} label="Step goal">
        <form className="stack" onSubmit={(e) => {
          e.preventDefault();
          settings.mutate({ goal: Number(goal) }, {
            onSuccess: () => { toast("Step goal saved."); setGoalOpen(false); },
            onError: (err) => toast(errorMessage(err), "error"),
          });
        }}>
          <h2>Daily step goal</h2>
          <input className="input" type="number" inputMode="numeric" min={1000} max={30000} step={500} value={goal}
            onChange={(e) => setGoal(e.target.value)} aria-label="Daily step goal" />
          <p className="small dim">Most people do well with a goal a little above what they already walk. 7,000–10,000 a day is a great range for weight loss.</p>
          <button className="btn btn--primary btn--block" disabled={settings.isPending}>Save goal</button>
        </form>
      </Modal>
    </section>
  );
}

/** "Bodyweight first" pitch shown while the marathon plan is the focus. */
export function ForgeTeaser() {
  return (
    <Link to="/forge" className="holo row forge-teaser">
      <Portrait c={CREW.brakka} size={48} />
      <div className="grow">
        <span className="label">The Forge</span>
        <b>Bodyweight program</b>
        <p className="small dim clamp-2">Strength sessions that grow with you, a fitness trial every month and a daily steps goal.</p>
      </div>
      <Icon name="chevronRight" className="faint" />
    </Link>
  );
}
