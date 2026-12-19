/** The Forge: the bodyweight-first program, movement levels, fitness trials and daily steps. */
import { useState } from "react";
import { Link } from "react-router";
import { useUser } from "../auth/AuthContext";
import { errorMessage } from "../lib/api";
import { CREW } from "../lib/crew";
import { DAYS_LABEL, useForge, useForgeSettings, useSetLevel, useSteps } from "../lib/forge";
import { shortDate } from "../lib/format";
import type { ForgeSettings, ForgeState } from "../lib/types";
import { Planet } from "../components/Art";
import { ForgeMissionCard, LevelPips, LevelRow, StepsPanel, TrialHistory } from "../components/Forge";
import { Icon } from "../components/Icon";
import { Portrait } from "../components/Portrait";
import { ErrorPanel, Loading, MissionRow, Modal, Segmented, TopBar, useToast } from "../components/ui";

export function Forge() {
  const q = useForge();
  if (q.isLoading) return <Loading />;
  if (q.error || !q.data) return <main className="page"><ErrorPanel message={errorMessage(q.error)} onRetry={() => q.refetch()} /></main>;
  return <ForgeView f={q.data} />;
}

function ForgeView({ f }: { f: ForgeState }) {
  const active = f.focus === "bodyweight";
  return (
    <main className="page">
      {!active && <TopBar back />}
      <header className="forge-hero">
        <Planet code="forge" color={f.station.color} size={76} glow />
        <div className="grow stack stack--sm" style={{ gap: 2 }}>
          <span className="label">{f.station.biome}</span>
          <h1>The Forge</h1>
          <span className="small dim">{active ? "Bodyweight first · your main program" : "Bodyweight program · not active"}</span>
        </div>
      </header>
      {active ? <ActiveProgram f={f} /> : <Pitch f={f} />}
      <LevelsSection f={f} />
      <section className="holo stack" id="trials">
        <div className="row row--between">
          <span className="label">Fitness trials</span>
          <span className="small dim">{f.counts.trials} logged</span>
        </div>
        <TrialHistory trials={f.trials} />
        {!f.next_trial && (
          <Link className="btn btn--ghost btn--block" to="/forge/trial"><Icon name="k_trial" size={18} /> {f.trials.length ? "Take a trial now" : "Take your baseline trial"}</Link>
        )}
      </section>
      <StepsSection />
      <FreeSessions f={f} />
      {active && <SettingsSection f={f} />}
      {active && <ReturnToMarathon f={f} />}
    </main>
  );
}

/* ------------------------------------------------------------------ active program */

function ActiveProgram({ f }: { f: ForgeState }) {
  const user = useUser();
  const b = f.block;
  const todayIso = f.today;
  return (
    <>
      {b && (
        <section className="holo stack">
          <div className="row row--between">
            <span className="label">Block {b.number} · week {b.week} of 4</span>
            <span className="small dim">{b.work_sec}s on / {b.rest_sec}s off</span>
          </div>
          <div className="block-weeks" aria-hidden>
            {[1, 2, 3, 4].map((w) => <i key={w} className={w < b.week ? "done" : w === b.week ? "now" : ""}>{w === 4 ? "T" : w}</i>)}
          </div>
          <p className="small dim">
            {b.week === 4
              ? "Lighter week: one round fewer, then the monthly trial to move your levels."
              : `Each week in a block works a little longer and rests a little less. Week 4 eases off and ends with a trial.`}
          </p>
          {b.start > f.today ? (
            <p className="small"><Icon name="calendar" size={14} className="inline-icon" /> Your program starts {shortDate(b.start)}{f.next_trial ? " with a baseline trial" : ""}.</p>
          ) : (
            <>
              <div className="row row--between small">
                <span>This week</span>
                <b>{f.week.sessions_done} of {f.week.sessions_planned} sessions</b>
              </div>
              <div className="session-progress" aria-hidden>
                <i style={{ width: `${f.week.sessions_planned ? (f.week.sessions_done / f.week.sessions_planned) * 100 : 0}%` }} />
              </div>
            </>
          )}
        </section>
      )}
      {f.next_trial && <ForgeMissionCard m={f.next_trial} today={todayIso} />}
      {f.next_session && <ForgeMissionCard m={f.next_session} routine={f.next_session.routine} today={todayIso} />}
      {!f.next_session && !f.next_trial && (
        <section className="holo stack">
          <p className="small">No Forge sessions left on the schedule.</p>
          <Link className="btn btn--ghost btn--block" to="/plan/edit">Set up a new plan</Link>
        </section>
      )}
      {f.week.missions.length > 0 && (
        <section className="stack stack--sm">
          <h2>This week</h2>
          {f.week.missions.map((m) => <MissionRow key={m.id} m={m} units={user.profile.units} today={todayIso} />)}
          <Link to="/missions" className="small">Full plan with runs →</Link>
        </section>
      )}
    </>
  );
}

/* ------------------------------------------------------------------ pitch (marathon focus) */

function Pitch({ f }: { f: ForgeState }) {
  const [s, setS] = useState<ForgeSettings>(f.settings);
  const save = useForgeSettings();
  const toast = useToast();
  const [confirm, setConfirm] = useState(false);
  const brakka = CREW.brakka;
  const over = s.days + s.runs > f.options.max_weekly;
  return (
    <>
      <section className="holo stack">
        <div className="row" style={{ alignItems: "flex-start" }}>
          <Portrait c={brakka} size={56} />
          <div className="grow">
            <b>{brakka.name}</b>
            <p className="small">"Running's one tool. Out here we build the whole frame: legs, back, arms, core. Give me a few short sessions a week and I'll make you hard to break."</p>
          </div>
        </div>
        <span className="label">Bodyweight first</span>
        <ul className="small bullet-list">
          <li><b>{s.days} strength sessions a week</b>, {s.minutes} minutes each, no equipment. Each move has an easier and a harder version.</li>
          <li><b>Progressive</b>: 4-week blocks that work a bit longer each week, then a lighter week.</li>
          <li><b>Fitness trial every month</b> that moves your levels up the ladder.</li>
          <li><b>Daily steps goal</b> that grows with you.</li>
          <li>{s.runs ? <><b>{s.runs} easy run{s.runs === 1 ? "" : "s"} a week</b> keep your engine ticking.</> : "No runs scheduled; add some any time."}</li>
        </ul>
        <p className="small dim">
          Your marathon plan pauses from today; past runs, XP and planets stay. {f.marathon.race_date
            ? f.marathon.can_switch_back
              ? `You can return to it while at least ${f.marathon.min_weeks} weeks remain before ${shortDate(f.marathon.race_date)}.`
              : `Your race is under ${f.marathon.min_weeks + 1} weeks away, so switching back later means a new race date.`
            : ""}
        </p>
      </section>
      <ProgramSettings s={s} setS={setS} f={f} />
      <button className="btn btn--primary btn--block" disabled={!f.has_plan || over || save.isPending} onClick={() => setConfirm(true)}>
        <Icon name="anvil" /> Switch to bodyweight first
      </button>
      {!f.has_plan && <p className="small dim">Set up your plan first.</p>}
      <Modal open={confirm} onClose={() => setConfirm(false)} label="Switch to bodyweight first">
        <div className="stack">
          <h2>Switch to bodyweight first?</h2>
          <p className="small">Your upcoming marathon missions are replaced with {s.days} Forge sessions and {s.runs} easy run{s.runs === 1 ? "" : "s"} a week, starting with a baseline fitness trial.</p>
          <button className="btn btn--primary btn--block" disabled={save.isPending} onClick={() =>
            save.mutate({ focus: "bodyweight", ...s }, {
              onSuccess: () => { setConfirm(false); toast("Welcome to the Forge."); window.scrollTo({ top: 0 }); },
              onError: (e) => toast(errorMessage(e), "error"),
            })}>
            {save.isPending ? "Building your program…" : "Switch"}
          </button>
          <button className="btn btn--ghost btn--block" onClick={() => setConfirm(false)}>Not now</button>
        </div>
      </Modal>
    </>
  );
}

/* ------------------------------------------------------------------ settings */

function ProgramSettings({ s, setS, f }: { s: ForgeSettings; setS: (s: ForgeSettings) => void; f: ForgeState }) {
  const over = s.days + s.runs > f.options.max_weekly;
  return (
    <section className="holo stack">
      <span className="label">Program</span>
      <div className="field">
        <span>Strength sessions a week</span>
        <Segmented label="Strength sessions a week" value={s.days} onChange={(v) => setS({ ...s, days: v })}
          options={f.options.days.map((d) => ({ value: d, label: String(d) }))} />
      </div>
      <div className="field">
        <span>Easy runs a week</span>
        <Segmented label="Easy runs a week" value={s.runs} onChange={(v) => setS({ ...s, runs: v })}
          options={f.options.runs.map((d) => ({ value: d, label: String(d) }))} />
      </div>
      <div className="field">
        <span>Session length</span>
        <Segmented label="Session length" value={s.minutes} onChange={(v) => setS({ ...s, minutes: v as ForgeSettings["minutes"] })}
          options={f.options.minutes.map((d) => ({ value: d, label: `${d} min` }))} />
      </div>
      <label className="toggle-row">
        <span className="grow">
          <b>Jumping moves at the top levels</b>
          <span className="small dim" style={{ display: "block" }}>Low-impact by default. Jumps only appear at level 6; turn off to keep a quiet version there too.</span>
        </span>
        <input type="checkbox" className="toggle" checked={s.jumps} onChange={(e) => setS({ ...s, jumps: e.target.checked })} />
      </label>
      {over && <p className="small warn-text">Keep at least one full rest day: sessions plus runs can be {f.options.max_weekly} a week at most.</p>}
      <p className="tiny dim">{DAYS_LABEL[s.days]} of strength{s.runs ? ` + ${s.runs} run${s.runs === 1 ? "" : "s"}` : ""} = {s.days + s.runs} training days, {7 - s.days - s.runs} rest.</p>
    </section>
  );
}

function SettingsSection({ f }: { f: ForgeState }) {
  const [s, setS] = useState<ForgeSettings>(f.settings);
  const save = useForgeSettings();
  const toast = useToast();
  const dirty = (Object.keys(s) as (keyof ForgeSettings)[]).some((k) => s[k] !== f.settings[k]);
  const reshape = s.days !== f.settings.days || s.runs !== f.settings.runs || s.minutes !== f.settings.minutes;
  return (
    <>
      <ProgramSettings s={s} setS={setS} f={f} />
      {dirty && (
        <div className="stack stack--sm">
          <button className="btn btn--primary btn--block" disabled={save.isPending || s.days + s.runs > f.options.max_weekly}
            onClick={() => save.mutate(s, { onSuccess: () => toast("Program updated."), onError: (e) => toast(errorMessage(e), "error") })}>
            {save.isPending ? "Saving…" : "Save program changes"}
          </button>
          {reshape && <p className="tiny dim">Upcoming sessions and runs are rescheduled from today. Done sessions stay.</p>}
          <button className="linkish small" onClick={() => setS(f.settings)}>Undo changes</button>
        </div>
      )}
    </>
  );
}

function ReturnToMarathon({ f }: { f: ForgeState }) {
  const save = useForgeSettings();
  const toast = useToast();
  const [confirm, setConfirm] = useState(false);
  return (
    <section className="holo stack">
      <span className="label">Marathon plan</span>
      <p className="small dim">
        {f.marathon.race_date
          ? f.marathon.can_switch_back
            ? `Ready to make running the focus again? A fresh marathon plan builds from today to ${shortDate(f.marathon.race_date)} (${f.marathon.weeks_to_race} weeks). Your Forge levels and trials stay.`
            : `Your race on ${shortDate(f.marathon.race_date)} is under ${f.marathon.min_weeks + 1} weeks away, too close for a full build. Pick a later race to switch back.`
          : "No race date set."}
      </p>
      {f.marathon.can_switch_back
        ? <button className="btn btn--ghost btn--block" onClick={() => setConfirm(true)}><Icon name="k_long" size={18} /> Return to the marathon plan</button>
        : <Link className="btn btn--ghost btn--block" to="/plan/edit"><Icon name="edit" size={18} /> Choose a new race</Link>}
      <Modal open={confirm} onClose={() => setConfirm(false)} label="Return to the marathon plan">
        <div className="stack">
          <h2>Back to the marathon plan?</h2>
          <p className="small">Upcoming Forge sessions are replaced with a marathon build to race day. Strength sessions stay available any time from the Forge.</p>
          <button className="btn btn--primary btn--block" disabled={save.isPending} onClick={() =>
            save.mutate({ focus: "marathon" }, {
              onSuccess: () => { setConfirm(false); toast("Marathon plan is back on."); },
              onError: (e) => toast(errorMessage(e), "error"),
            })}>
            {save.isPending ? "Plotting the route…" : "Switch back"}
          </button>
          <button className="btn btn--ghost btn--block" onClick={() => setConfirm(false)}>Stay in the Forge</button>
        </div>
      </Modal>
    </section>
  );
}

/* ------------------------------------------------------------------ levels, steps, free sessions */

function LevelsSection({ f }: { f: ForgeState }) {
  const setLevel = useSetLevel();
  const toast = useToast();
  return (
    <section className="holo stack" id="levels">
      <div className="row row--between">
        <span className="label">Movement levels</span>
        <span className="small dim">tap a move for its ladder</span>
      </div>
      <ul className="level-list">
        {f.levels.map((lv) => (
          <LevelRow key={lv.pattern} lv={lv} busy={setLevel.isPending}
            onChange={(level) => setLevel.mutate({ pattern: lv.pattern, level }, { onError: (e) => toast(errorMessage(e), "error") })} />
        ))}
      </ul>
      <p className="tiny dim">Trials move these by one rung at most. You can also step up or down here or during a session.</p>
    </section>
  );
}

function StepsSection() {
  const q = useSteps();
  if (!q.data) return null;
  return <StepsPanel s={q.data} />;
}

function FreeSessions({ f }: { f: ForgeState }) {
  return (
    <section className="stack stack--sm">
      <h2>Any-time sessions</h2>
      <p className="small dim">Extra sessions earn XP and count in your history. To tick off a planned session, start it from its card.</p>
      {f.routines.map((r) => (
        <Link key={r.code} to={`/forge/session/${r.code}`} className="holo row forge-routine">
          <div className="grow">
            <b>{r.name.replace(/^Forge: /, "")}</b>
            <p className="small dim clamp-2">{r.summary}</p>
            <p className="tiny dim">{r.minutes} min · {r.rounds} rounds · {r.moves?.length ?? r.exercises.length} moves</p>
          </div>
          <LevelPips level={r.level ?? 1} label={`Average level ${r.level ?? 1}`} />
          <Icon name="chevronRight" className="faint" />
        </Link>
      ))}
    </section>
  );
}
