import { useEffect, useMemo, useRef } from "react";
import { Link } from "react-router";
import { useUser } from "../auth/AuthContext";
import { ApiError, errorMessage } from "../lib/api";
import { dist, distLabel, isoDate, longDate, shortDate } from "../lib/format";
import { usePlan } from "../lib/queries";
import { isForgeMission } from "../lib/forge";
import type { Mission } from "../lib/types";
import { Planet } from "../components/Art";
import { Icon } from "../components/Icon";
import { ErrorPanel, Loading, MissionRow, PageTitle } from "../components/ui";

const PLANET: Record<string, { name: string; color: string }> = {
  dunerra: { name: "Dunerra", color: "#f2b25c" },
  glacivar: { name: "Glacivar", color: "#8fdcff" },
  verdalis: { name: "Verdalis", color: "#6be08a" },
  pyrrhos: { name: "Pyrrhos", color: "#ff7a45" },
  nimbara: { name: "Nimbara", color: "#e7b8ff" },
  aurelia: { name: "Aurelia Prime", color: "#ffd95a" },
  forge: { name: "The Forge", color: "#ff9a52" },
};

export function Missions() {
  const user = useUser();
  const units = user.profile.units;
  const { data: plan, isLoading, error, refetch } = usePlan();
  const today = isoDate(new Date());
  const currentRef = useRef<HTMLDetailsElement>(null);

  const weeks = useMemo(() => {
    const map = new Map<number, Mission[]>();
    for (const m of plan?.workouts ?? []) {
      if (!map.has(m.week_index)) map.set(m.week_index, []);
      map.get(m.week_index)!.push(m);
    }
    return [...map.entries()].sort((a, b) => a[0] - b[0]);
  }, [plan]);

  const currentWeekPos = weeks.findIndex(([, ms]) => ms.some((m) => m.date >= today));
  useEffect(() => {
    if (plan && currentRef.current && currentWeekPos > 1) currentRef.current.scrollIntoView({ block: "start", behavior: "auto" });
  }, [plan, currentWeekPos]);

  if (isLoading) return <Loading />;
  if (error instanceof ApiError && error.status === 404) {
    return (
      <main className="page">
        <PageTitle kicker="Flight plan" title="No course plotted" />
        <div className="holo empty">
          <p>Let BX-42 plot your marathon plan.</p>
          <Link to="/plan/edit" className="btn btn--primary">Plot a course</Link>
        </div>
      </main>
    );
  }
  if (error || !plan) return <main className="page"><ErrorPanel message={errorMessage(error)} onRetry={() => refetch()} /></main>;

  const weekly = new Map(plan.summary.weekly.map((w) => [w.week, w]));
  const currentWeek = weeks.find(([, ms]) => ms.some((m) => m.date >= today))?.[0];

  return (
    <main className="page">
      {plan.summary.focus === "bodyweight" ? (
        <PageTitle kicker="Flight plan · bodyweight first" title="The Forge program">
          <p className="dim small">Strength sessions, easy runs and monthly trials. Race date kept: {longDate(plan.race_date)}.</p>
        </PageTitle>
      ) : (
        <PageTitle kicker="Flight plan" title={plan.params.race_name || "The Marathon"}>
          <p className="dim small">{longDate(plan.race_date)} · {plan.weeks} weeks</p>
        </PageTitle>
      )}
      <div className="row">
        <Link to="/plan/edit" className="btn btn--ghost btn--sm"><Icon name="edit" size={16} /> Recalibrate</Link>
        <Link to="/log" className="btn btn--ghost btn--sm"><Icon name="plus" size={16} /> Log a run</Link>
      </div>

      <div className="phase-strip" role="list">
        {plan.summary.phases.map((ph, i) => (
          <div key={`${ph.phase}-${i}`} className="phase-strip__item" role="listitem">
            <Planet code={ph.planet} color={PLANET[ph.planet].color} size={38} />
            <span className="tiny">{PLANET[ph.planet].name}</span>
            <span className="tiny faint">{ph.phase === "race" ? "Race" : `W${ph.start_week}–${ph.end_week}`}</span>
          </div>
        ))}
      </div>

      {weeks.map(([wk, missions]) => {
        const info = weekly.get(wk);
        const runs = missions.filter((m) => m.kind !== "strength" && m.kind !== "trial");
        const forgeMs = missions.filter(isForgeMission);
        const done = runs.filter((m) => m.status === "completed" || m.status === "partial").length
          + forgeMs.filter((m) => m.status === "done").length;
        const km = runs.reduce((s, m) => s + (m.target_distance_km ?? 0), 0);
        const planet = PLANET[missions[0].planet] ?? PLANET.dunerra;
        const isCurrent = wk === currentWeek;
        const past = missions.every((m) => m.date < today);
        return (
          <details key={wk} className={`holo week-card${isCurrent ? " is-current" : ""}${past ? " is-past" : ""}`} open={isCurrent} ref={isCurrent ? currentRef : undefined}>
            <summary className="row">
              <span className="week-card__planet" style={{ background: planet.color }} aria-hidden="true" />
              <div className="grow">
                <div className="row" style={{ gap: 8 }}>
                  <b>{wk === 0 ? "Launch prep" : `Week ${wk}`}</b>
                  {info?.cutback && <span className="chip">Cutback</span>}
                  {isCurrent && <span className="chip chip--blade">Now</span>}
                </div>
                <span className="small dim">
                  {planet.name} · {shortDate(missions[0].date)}
                  {forgeMs.length ? ` · ${forgeMs.length} Forge` : ""}
                  {km > 0 || (!forgeMs.length && plan.summary.focus !== "bodyweight")
                    ? ` · ${dist(km, units, 0)} ${distLabel(units)}`
                    : runs.length ? ` · ${runs.length} run${runs.length === 1 ? "" : "s"}` : ""}
                </span>
              </div>
              <span className="num small dim">{done}/{runs.length + forgeMs.length}</span>
              <Icon name="chevronDown" size={18} className="faint week-card__chev" />
            </summary>
            <div className="stack stack--sm" style={{ marginTop: 12 }}>
              {missions.map((m) => <MissionRow key={m.id} m={m} units={units} today={today} />)}
            </div>
          </details>
        );
      })}
    </main>
  );
}
