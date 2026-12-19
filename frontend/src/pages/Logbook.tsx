import { useEffect, useState } from "react";
import { Link, useNavigate, useParams } from "react-router";
import { useUser } from "../auth/AuthContext";
import { api, errorMessage } from "../lib/api";
import { clock, dist, distLabel, KIND_LABEL, longDate, pace, paceLabel, relativeDay, isoDate } from "../lib/format";
import { outbox, type QueuedRun } from "../lib/offline";
import { useInvalidateGame, useRun, useRuns } from "../lib/queries";
import { RouteMap } from "../components/Charts";
import { Icon } from "../components/Icon";
import { ErrorPanel, Field, Loading, Modal, PageTitle, TopBar, useToast } from "../components/ui";

const SOURCE: Record<string, string> = { gps: "GPS", manual: "Manual", gpx: "GPX" };

export function Logbook() {
  const user = useUser();
  const units = user.profile.units;
  const { data, isLoading, error, refetch } = useRuns();
  const [queued, setQueued] = useState<QueuedRun[]>([]);
  useEffect(() => {
    void outbox().then((items) => setQueued(items.filter((i) => (i.kind ?? "run") === "run")));
  }, [data]);
  const today = isoDate(new Date());

  return (
    <main className="page">
      <div className="row row--between">
        <PageTitle kicker="Captain's" title="Logbook" />
        <Link to="/log" className="btn btn--ghost btn--sm"><Icon name="plus" size={16} /> Log run</Link>
      </div>
      {queued.length > 0 && (
        <div className="holo holo--flat row">
          <Icon name="wifiOff" className="gold" />
          <p className="small">{queued.length} run{queued.length > 1 ? "s" : ""} waiting to sync. They'll upload automatically when you're online.</p>
        </div>
      )}
      {isLoading ? <Loading /> : error ? <ErrorPanel message={errorMessage(error)} onRetry={() => refetch()} /> : !data?.runs.length ? (
        <div className="holo empty">
          <Icon name="log" size={34} />
          <p>No runs logged yet. Your first entry unlocks <b>First Steps</b>.</p>
          <Link to="/run" className="btn btn--primary btn--sm">Launch a run</Link>
        </div>
      ) : (
        <div className="stack stack--sm">
          {data.runs.map((r) => (
            <Link key={r.id} to={`/logbook/${r.id}`} className="holo holo--flat run-row">
              <div className="run-row__map">
                {r.route_preview ? <RouteMap polyline={r.route_preview} height={56} compact /> : <Icon name={r.source === "manual" ? "edit" : "route"} className="faint" />}
              </div>
              <div className="grow">
                <div className="row row--between">
                  <b className="num">{dist(r.distance_km, units, 2)} {distLabel(units)}</b>
                  <span className="tiny faint">{relativeDay(r.local_date, today)}</span>
                </div>
                <div className="small dim">{clock(r.duration_sec)} · {pace(r.duration_sec / r.distance_km, units)} {paceLabel(units)}</div>
                <div className="tiny faint">{r.workout_title ?? "Free run"} · {SOURCE[r.source]}</div>
              </div>
            </Link>
          ))}
        </div>
      )}
    </main>
  );
}

export function RunDetailView() {
  const { id = "" } = useParams();
  const user = useUser();
  const units = user.profile.units;
  const nav = useNavigate();
  const toast = useToast();
  const invalidate = useInvalidateGame();
  const { data: r, isLoading, error, refetch } = useRun(id);
  const [editing, setEditing] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [notes, setNotes] = useState("");
  const [rpe, setRpe] = useState<number | null>(null);

  if (isLoading) return <Loading />;
  if (error || !r) return <main className="page"><TopBar back="/logbook" /><ErrorPanel message={errorMessage(error)} onRetry={() => refetch()} /></main>;

  const avg = r.duration_sec / r.distance_km;
  const remove = async () => {
    try {
      await api(`/runs/${r.id}`, { method: "DELETE" });
      await invalidate();
      toast("Run deleted. XP and badges recalculated.");
      nav("/logbook", { replace: true });
    } catch (e) {
      toast(errorMessage(e), "error");
    }
  };
  const saveEdit = async () => {
    try {
      await api(`/runs/${r.id}`, { method: "PATCH", body: { notes: notes.trim() || null, rpe } });
      await invalidate();
      await refetch();
      setEditing(false);
    } catch (e) {
      toast(errorMessage(e), "error");
    }
  };

  return (
    <main className="page">
      <TopBar back="/logbook" right={
        <button className="avatar-btn" aria-label="Edit run" onClick={() => { setNotes(r.notes ?? ""); setRpe(r.rpe); setEditing(true); }}><Icon name="edit" /></button>
      } />
      <PageTitle kicker={longDate(r.local_date)} title={`${dist(r.distance_km, units, 2)} ${distLabel(units)}`}>
        <p className="small dim">{r.workout_title ? `${KIND_LABEL[r.workout_kind!]} · ${r.workout_title}` : "Free run"} · {SOURCE[r.source]}</p>
      </PageTitle>
      {r.route && <section className="holo route-card"><RouteMap polyline={r.route} height={200} /></section>}
      <section className="holo grid-3">
        <div className="stat"><span className="stat__value">{clock(r.duration_sec)}</span><span className="stat__label">Moving time</span></div>
        <div className="stat"><span className="stat__value">{pace(avg, units)}</span><span className="stat__label">Avg {paceLabel(units)}</span></div>
        <div className="stat"><span className="stat__value">{r.rpe ?? "—"}</span><span className="stat__label">Effort</span></div>
        {r.elevation_gain_m != null && <div className="stat"><span className="stat__value">{Math.round(r.elevation_gain_m)}<small>m</small></span><span className="stat__label">Climb</span></div>}
        {r.avg_hr != null && <div className="stat"><span className="stat__value">{r.avg_hr}<small>bpm</small></span><span className="stat__label">Avg HR</span></div>}
        {r.elapsed_sec != null && r.elapsed_sec > r.duration_sec + 30 && <div className="stat"><span className="stat__value">{clock(r.elapsed_sec)}</span><span className="stat__label">Elapsed</span></div>}
      </section>
      {r.splits.length > 0 && (
        <section className="holo stack stack--sm">
          <span className="label">Splits (per km)</span>
          {r.splits.map((sec, i) => {
            const fastest = Math.min(...r.splits), slowest = Math.max(...r.splits);
            const w = slowest === fastest ? 1 : 0.35 + 0.65 * (1 - (sec - fastest) / (slowest - fastest));
            return (
              <div key={i} className="split-row">
                <span className="num tiny faint">{i + 1}</span>
                <div className="split-row__bar"><i style={{ width: `${w * 100}%` }} /></div>
                <span className="num small">{clock(sec)}</span>
              </div>
            );
          })}
        </section>
      )}
      {r.notes && (
        <section className="holo">
          <span className="label">Captain's log</span>
          <p style={{ marginTop: 6, whiteSpace: "pre-wrap" }}>{r.notes}</p>
        </section>
      )}
      <button className="linkish small" style={{ color: "var(--danger)" }} onClick={() => setConfirmDelete(true)}>
        <Icon name="trash" size={14} className="inline-icon" /> Delete run
      </button>

      <Modal open={editing} onClose={() => setEditing(false)} label="Edit run">
        <div className="stack">
          <h2>Edit entry</h2>
          <div className="field">
            <span>Effort</span>
            <div className="rpe-grid">
              {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
                <button key={n} type="button" aria-pressed={rpe === n} className={`rpe rpe--${n}`} onClick={() => setRpe(n)}>{n}</button>
              ))}
            </div>
          </div>
          <Field label="Captain's log">
            <textarea className="textarea" value={notes} onChange={(e) => setNotes(e.target.value)} maxLength={2000} />
          </Field>
          <button className="btn btn--primary btn--block" onClick={saveEdit}>Save</button>
        </div>
      </Modal>
      <Modal open={confirmDelete} onClose={() => setConfirmDelete(false)} label="Delete run" center>
        <div className="stack">
          <h2>Delete this run?</h2>
          <p className="small dim">XP, mission progress and achievements will be recalculated.</p>
          <button className="btn btn--danger btn--block" onClick={remove}>Delete</button>
          <button className="btn btn--ghost btn--block" onClick={() => setConfirmDelete(false)}>Cancel</button>
        </div>
      </Modal>
    </main>
  );
}
