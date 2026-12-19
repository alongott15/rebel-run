import { useEffect } from "react";
import { Link, useSearchParams } from "react-router";
import { useUser } from "../auth/AuthContext";
import { errorMessage } from "../lib/api";
import { CREW } from "../lib/crew";
import { useMarkReportSeen, useReport, weekRange } from "../lib/extras";
import { dist, distLabel, humanDuration, shortDate } from "../lib/format";
import type { Units, WeeklyReport } from "../lib/types";
import { Emblem } from "../components/Art";
import { Icon } from "../components/Icon";
import { Portrait } from "../components/Portrait";
import { ErrorPanel, Loading, PageTitle, TopBar } from "../components/ui";

const VARIANT = { wall: "wall", incline: "incline", knee: "knee", full: "full" } as Record<string, string>;

export function ReportPage() {
  const user = useUser();
  const [params, setParams] = useSearchParams();
  const start = params.get("week");
  const { data, isLoading, error, refetch, isFetching } = useReport(start);
  const markSeen = useMarkReportSeen();
  const report = data?.report ?? null;
  const reportStart = report?.start;
  const seen = report?.seen;

  useEffect(() => {
    if (reportStart && seen === false) markSeen.mutate(reportStart);
  }, [reportStart, seen]);

  if (isLoading) return <Loading />;
  if (error) return <main className="page"><TopBar back /><ErrorPanel message={errorMessage(error)} onRetry={() => refetch()} /></main>;
  if (!report) {
    return (
      <main className="page">
        <TopBar back />
        <PageTitle kicker="Weekly mission report" title="First report incoming">
          <p className="dim">
            Reports arrive on Sunday evening.{data?.first_report_on ? ` Your first one lands on ${shortDate(data.first_report_on)}.` : ""}
          </p>
        </PageTitle>
      </main>
    );
  }
  const go = (s: string | null) => s && setParams({ week: s }, { replace: true });
  return (
    <main className={`page report${isFetching ? " is-refreshing" : ""}`}>
      <TopBar back />
      <div className="row row--between report-nav">
        <button className="btn btn--ghost btn--sm" disabled={!report.prev_start} onClick={() => go(report.prev_start)} aria-label="Previous week">
          <Icon name="chevronLeft" size={16} /> Earlier
        </button>
        <span className="small dim num">{weekRange(report.start, report.end)}</span>
        <button className="btn btn--ghost btn--sm" disabled={!report.next_start} onClick={() => go(report.next_start)} aria-label="Next week">
          Later <Icon name="chevronRight" size={16} />
        </button>
      </div>
      <ReportBody r={report} units={user.profile.units} name={user.display_name} />
    </main>
  );
}

function ReportBody({ r, units, name }: { r: WeeklyReport; units: Units; name: string }) {
  const speaker = CREW[r.speaker] ?? CREW.vela;
  const runs = r.runs;
  return (
    <>
      <PageTitle kicker="Weekly mission report" title={r.headline} />
      <section className="holo holo--hud stack report-transmission">
        <div className="row" style={{ alignItems: "flex-start" }}>
          <Portrait c={speaker} size={56} />
          <div className="grow stack stack--sm">
            <span className="label">{speaker.name} · transmission for {name}</span>
            {r.lines.map((l) => <p key={l} className="small">{l}</p>)}
          </div>
        </div>
      </section>

      <div className="grid-3">
        <Stat value={r.sector.missions ? `${Math.round((r.sector.score ?? 0) * 100)}` : "–"} unit={r.sector.missions ? "%" : ""}
          label={r.sector.flawless ? "flawless" : r.sector.cleared ? "sector cleared" : "sector score"} gold={r.sector.cleared} />
        <Stat value={`+${r.xp.toLocaleString()}`} unit="XP" label="earned" />
        <Stat value={String(r.badges.length)} label="new insignia" />
      </div>

      {(runs.planned > 0 || runs.logged > 0) && (
        <section className="holo stack">
          <span className="label">Runs</span>
          <div className="grid-3">
            <Stat flat value={dist(runs.km, units)} unit={distLabel(units)} label={runs.km_planned ? `of ${dist(runs.km_planned, units)} planned` : "run"} />
            <Stat flat value={String(runs.logged)} label={runs.logged === 1 ? "run" : "runs"} />
            <Stat flat value={runs.seconds ? humanDuration(runs.seconds) : "–"} label="moving time" />
          </div>
          {runs.planned > 0 && (
            <p className="small dim">
              {runs.completed} of {runs.planned} run missions complete{runs.partial ? `, ${runs.partial} partial` : ""}{runs.missed ? `, ${runs.missed} missed` : ""}.
              {runs.longest_km >= 1 ? ` Longest: ${dist(runs.longest_km, units)} ${distLabel(units)}.` : ""}
            </p>
          )}
        </section>
      )}

      {(r.forge.planned > 0 || r.sessions.strength + r.sessions.mobility > 0 || r.trials.length > 0) && (
        <section className="holo stack">
          <span className="label">Strength &amp; mobility</span>
          {r.forge.planned > 0 && <p className="small"><Icon name="anvil" size={14} /> {r.forge.done} of {r.forge.planned} Forge sessions{r.forge.missed ? ` · ${r.forge.missed} missed` : ""}</p>}
          {r.sessions.strength + r.sessions.mobility > 0 && (
            <p className="small dim">
              {r.sessions.strength} strength · {r.sessions.mobility} mobility · {r.sessions.minutes} min in total
            </p>
          )}
          {r.trials.map((t) => (
            <p key={t.date} className="small">
              <b>{t.baseline ? "Baseline trial" : "Monthly trial"}</b> · {t.pushups} {VARIANT[t.pushup_variant] ?? ""} push-ups · {t.squats} squats · {t.plank_sec} s plank
            </p>
          ))}
        </section>
      )}

      {(r.steps || r.body || r.medbay.checkins > 0) && (
        <section className="holo stack">
          <span className="label">Body &amp; recovery</span>
          {r.steps && (
            <p className="small"><Icon name="steps" size={14} /> {r.steps.average.toLocaleString()} steps a day on average{r.steps.goal ? ` · goal hit on ${r.steps.on_goal} of ${r.steps.days} days` : ""}</p>
          )}
          {r.body && r.body.weigh_ins > 0 && (
            <p className="small">
              {r.body.weigh_ins} weigh-in{r.body.weigh_ins === 1 ? "" : "s"}
              {r.body.direction && ` · trend ${r.body.direction === "flat" ? "holding steady" : r.body.direction === "down" ? "heading down" : "heading up"}`}
              {r.body.change_kg != null && r.body.direction !== "flat" && ` (${r.body.change_kg > 0 ? "+" : ""}${r.body.change_kg} kg)`}
            </p>
          )}
          {r.medbay.checkins > 0 && (
            <p className="small dim">
              {r.medbay.checkins} med-bay scan{r.medbay.checkins === 1 ? "" : "s"} · average readiness {r.medbay.readiness}
              {r.medbay.red_days ? ` · ${r.medbay.red_days} red day${r.medbay.red_days === 1 ? "" : "s"}` : ""}
            </p>
          )}
        </section>
      )}

      {r.badges.length > 0 && (
        <section className="holo stack">
          <span className="label">New insignia</span>
          <div className="badge-strip">
            {r.badges.map((b) => (
              <div key={b.code} className="badge-mini">
                <Emblem a={b} size={52} />
                <span className="tiny">{b.name}</span>
              </div>
            ))}
          </div>
        </section>
      )}

      <section className="holo stack">
        <span className="label">Next week</span>
        {r.next_week.missions ? (
          <>
            <p className="small">
              {r.next_week.missions} mission{r.next_week.missions === 1 ? "" : "s"}
              {r.next_week.runs ? ` · ${r.next_week.runs} run${r.next_week.runs === 1 ? "" : "s"} (${dist(r.next_week.km_planned, units)} ${distLabel(units)})` : ""}
              {r.next_week.forge ? ` · ${r.next_week.forge} Forge session${r.next_week.forge === 1 ? "" : "s"}` : ""}
              {r.next_week.trial ? " · fitness trial" : ""}
            </p>
            {r.next_week.key && (
              <Link to={`/missions/${r.next_week.key.id}`} className="row row--between small">
                <span>Key mission: <b>{r.next_week.key.title}</b> · {r.next_week.key.weekday}</span>
                <Icon name="chevronRight" size={14} />
              </Link>
            )}
          </>
        ) : (
          <p className="small dim">Nothing planned yet.</p>
        )}
      </section>
    </>
  );
}

function Stat({ value, unit, label, gold = false, flat = false }: { value: string; unit?: string; label: string; gold?: boolean; flat?: boolean }) {
  const inner = (
    <>
      <span className={`stat__value${gold ? " gold" : ""}`}>{value}{unit && <small>{unit}</small>}</span>
      <span className="stat__label">{label}</span>
    </>
  );
  return flat ? <div className="stat">{inner}</div> : <section className="holo holo--flat stat">{inner}</section>;
}
