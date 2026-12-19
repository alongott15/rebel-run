import { useState } from "react";
import { Link, useNavigate, useParams } from "react-router";
import { useUser } from "../auth/AuthContext";
import { errorMessage } from "../lib/api";
import { addDays, clock, dist, distLabel, isoDate, KIND_LABEL, longDate, missionTarget, pace, paceLabel } from "../lib/format";
import { buildTimeline } from "../lib/intervals";
import { useMission, usePatchMission, usePlan } from "../lib/queries";
import { forgeSessionLink, isForgeMission } from "../lib/forge";
import type { Mission, Paces, Units } from "../lib/types";
import { Planet } from "../components/Art";
import { Icon, KindIcon } from "../components/Icon";
import { ErrorPanel, Field, Loading, Modal, StatusChip, TopBar, useToast } from "../components/ui";
import { BossCard } from "../components/Story";

const PLANET_COLOR: Record<string, string> = {
  dunerra: "#f2b25c", glacivar: "#8fdcff", verdalis: "#6be08a", pyrrhos: "#ff7a45", nimbara: "#e7b8ff", aurelia: "#ffd95a",
  forge: "#ff9a52",
};
const PLANET_NAME: Record<string, string> = {
  dunerra: "Dunerra", glacivar: "Glacivar", verdalis: "Verdalis", pyrrhos: "Pyrrhos", nimbara: "Nimbara", aurelia: "Aurelia Prime",
  forge: "The Forge",
};

function paceFor(zone: string | undefined, paces: Paces | null | undefined, units: Units): string | null {
  if (!paces || !zone) return null;
  const range = (r: [number, number]) => `${pace(r[0], units)}–${pace(r[1], units)} ${paceLabel(units)}`;
  switch (zone) {
    case "easy": return `Easy pace ${range(paces.easy)}`;
    case "long": return `Long-run pace ${range(paces.long)}`;
    case "tempo": return `Tempo pace ${range(paces.tempo)}`;
    case "interval": return `Interval pace ${range(paces.interval)}`;
    case "marathon": return `Marathon pace ${pace(paces.marathon, units)} ${paceLabel(units)}`;
    default: return null;
  }
}

function StructureBar({ m }: { m: Mission }) {
  const tl = buildTimeline(m.structure).filter((p) => p.end !== null);
  if (!tl.length) return null;
  const total = tl[tl.length - 1].end!;
  return (
    <div className="stack stack--sm">
      <span className="label">Flight profile · {clock(total)}</span>
      <div className="structure-bar" role="img" aria-label="Interval structure">
        {tl.map((p, i) => (
          <i key={i} className={`seg seg--${p.kind}`} style={{ flexGrow: p.end! - p.start }} title={`${p.label} ${clock(p.end! - p.start)}`} />
        ))}
      </div>
      <div className="row row--wrap tiny dim" style={{ gap: 12 }}>
        <span className="row" style={{ gap: 6 }}><i className="seg-key seg--run" /> Effort</span>
        <span className="row" style={{ gap: 6 }}><i className="seg-key seg--walk" /> Recovery</span>
        <span className="row" style={{ gap: 6 }}><i className="seg-key seg--warmup" /> Warm-up / cool-down</span>
      </div>
    </div>
  );
}

export function MissionDetail() {
  const { id = "" } = useParams();
  const user = useUser();
  const units = user.profile.units;
  const nav = useNavigate();
  const toast = useToast();
  const { data: m, isLoading, error, refetch } = useMission(id);
  const plan = usePlan();
  const patch = usePatchMission();
  const [moving, setMoving] = useState(false);
  const [newDate, setNewDate] = useState("");
  const today = isoDate(new Date());

  if (isLoading) return <Loading />;
  if (error || !m) return <main className="page"><TopBar back="/missions" /><ErrorPanel message={errorMessage(error)} onRetry={() => refetch()} /></main>;

  const isRun = m.kind !== "strength" && m.kind !== "trial";
  const forge = isForgeMission(m);
  const trial = m.kind === "trial";
  const done = ["completed", "partial", "done"].includes(m.status);
  const zoneText = paceFor(m.structure?.zone, plan.data?.summary.paces, units);
  const act = (body: { status?: "planned" | "skipped" | "done"; date?: string }, msg: string) =>
    patch.mutate({ id: m.id, ...body }, {
      onSuccess: () => { toast(msg); void refetch(); },
      onError: (e) => toast(errorMessage(e), "error"),
    });

  const minMove = today > addDays(m.date, -7) ? today : addDays(m.date, -7);
  return (
    <main className="page">
      <TopBar back={true} right={<StatusChip status={m.status} />} />
      <section className="mission-hero" style={{ ["--planet" as string]: PLANET_COLOR[m.planet] }}>
        <Planet code={m.planet} color={PLANET_COLOR[m.planet]} size={72} glow />
        <div className="stack stack--sm grow">
          <span className="label">{m.structure?.block ? `Block ${m.structure.block} · week ${m.structure.block_week}` : m.week_index ? `Week ${m.week_index}` : "Launch prep"} · {PLANET_NAME[m.planet]}</span>
          <h1>{m.title}</h1>
          <span className="small dim">{longDate(m.date)}</span>
        </div>
      </section>

      <div className="row row--wrap" style={{ gap: 8 }}>
        <span className="chip chip--blade"><KindIcon kind={m.kind} size={14} /> {KIND_LABEL[m.kind]}</span>
        {missionTarget(m, units) && <span className="chip">{missionTarget(m, units)}</span>}
        <span className="chip chip--gold">+{m.xp} XP</span>
      </div>

      {(m.kind === "long" || m.kind === "race") && !["completed", "done"].includes(m.status) && <BossCard planet={m.planet} />}

      <section className="holo holo--hud scanlines">
        <span className="label">Briefing</span>
        <p className="briefing" style={{ marginTop: 6 }}>{m.briefing}</p>
      </section>

      <section className="holo stack">
        <span className="label">Orders</span>
        <p>{m.instructions}</p>
        {zoneText && <p className="small blade-text"><Icon name="clock" size={14} className="inline-icon" /> {zoneText}</p>}
        {m.structure?.mp_km ? <p className="small gold">Final {dist(m.structure.mp_km, units)} {distLabel(units)} at goal marathon effort.</p> : null}
        <StructureBar m={m} />
      </section>

      {m.run && (
        <Link to={`/logbook/${m.run.id}`} className="holo holo--flat row">
          <Icon name="check" className="blade-text" />
          <div className="grow">
            <b>Run logged</b>
            <div className="small dim">{dist(m.run.distance_km, units, 2)} {distLabel(units)} · {clock(m.run.duration_sec)}</div>
          </div>
          <Icon name="chevronRight" className="faint" />
        </Link>
      )}

      {isRun && !m.run && m.status !== "skipped" && (
        <div className="stack">
          <button className="btn btn--primary btn--block" onClick={() => nav(`/run?mission=${m.id}`)}><Icon name="launch" /> Launch mission</button>
          <div className="grid-2">
            <Link className="btn btn--ghost" to={`/log?mission=${m.id}`}><Icon name="edit" size={18} /> Log run</Link>
            {m.date >= today ? (
              <button className="btn btn--ghost" onClick={() => { setNewDate(m.date); setMoving(true); }}><Icon name="move" size={18} /> Move</button>
            ) : <span />}
          </div>
          <button className="linkish small" onClick={() => act({ status: "skipped" }, "Mission skipped. No penalty — fly the next one.")}>
            Skip this mission
          </button>
        </div>
      )}
      {m.status === "skipped" && (
        <button className="btn btn--ghost btn--block" onClick={() => act({ status: "planned" }, "Mission restored.")}>Restore mission</button>
      )}
      {forge && !done && m.status !== "skipped" && (
        <div className="stack">
          <Link className="btn btn--primary btn--block" to={trial ? `/forge/trial?workout=${m.id}` : forgeSessionLink(m)}>
            <Icon name="play" /> {trial ? "Start the fitness trial" : "Start Forge session"}
          </Link>
          <div className="grid-2">
            <Link className="btn btn--ghost" to="/forge"><Icon name="anvil" size={18} /> The Forge</Link>
            {m.date >= today ? (
              <button className="btn btn--ghost" onClick={() => { setNewDate(m.date); setMoving(true); }}><Icon name="move" size={18} /> Move</button>
            ) : <span />}
          </div>
          <button className="linkish small" onClick={() => act({ status: "skipped" }, trial ? "Trial skipped. Your levels stay as they are." : "Session skipped. No penalty — hit the next one.")}>
            Skip this {trial ? "trial" : "session"}
          </button>
        </div>
      )}
      {!isRun && !forge && !done && m.status !== "skipped" && (
        <Link className="btn btn--primary btn--block" to={`/sessions/strength_a?workout=${m.id}`}>
          <Icon name="play" /> Start guided session (bodyweight)
        </Link>
      )}
      {!isRun && !trial && m.status !== "skipped" && (
        <button className="btn btn--block btn--ghost" onClick={() => act({ status: done ? "planned" : "done" }, done ? "Marked as not done." : forge ? "Forge session complete!" : "Droid maintenance complete!")}>
          <Icon name={done ? "x" : "check"} /> {done ? "Mark as not done" : "Already done it? Mark complete"}
        </button>
      )}
      {trial && done && <Link className="btn btn--ghost btn--block" to="/forge#trials"><Icon name="k_trial" size={18} /> See your trial results</Link>}

      <Modal open={moving} onClose={() => setMoving(false)} label="Move mission">
        <div className="stack">
          <h2>Reschedule mission</h2>
          <p className="small dim">Life happens. Move this mission up to a week — try to keep a rest day before long runs.</p>
          <Field label="New date">
            <input className="input" type="date" value={newDate} min={minMove} max={addDays(m.date, 7)} onChange={(e) => setNewDate(e.target.value)} />
          </Field>
          <button className="btn btn--primary btn--block" disabled={!newDate || newDate === m.date} onClick={() => { setMoving(false); act({ date: newDate }, "Mission rescheduled."); }}>
            Confirm
          </button>
        </div>
      </Modal>
    </main>
  );
}
