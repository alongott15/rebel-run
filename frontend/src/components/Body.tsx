import { Link } from "react-router";
import { CREW } from "../lib/crew";
import { kg, rateLabel, trendWord } from "../lib/body";
import { shortDate } from "../lib/format";
import type { BodyCard, BodyPoint, Fuel, SessionSuggestion } from "../lib/types";
import { Icon } from "./Icon";
import { Portrait } from "./Portrait";

/** Weigh-ins as dots, the smoothed trend as a line and the goal as a dashed line. */
export function TrendChart({ points, goal, numbers = true, height = 160 }: {
  points: BodyPoint[]; goal?: number | null; numbers?: boolean; height?: number;
}) {
  if (points.length < 2) {
    return <p className="small dim">Log a few weigh-ins to see your trend. One reading a day or a few a week is plenty.</p>;
  }
  const W = 320, H = height, padL = numbers ? 34 : 8, padR = 8, padT = 10, padB = 20;
  const t0 = new Date(points[0].date).getTime();
  const t1 = new Date(points[points.length - 1].date).getTime();
  const span = Math.max(1, t1 - t0);
  const values = points.flatMap((p) => [p.weight_kg, p.trend_kg]).concat(goal != null ? [goal] : []);
  let lo = Math.min(...values), hi = Math.max(...values);
  const pad = Math.max(0.5, (hi - lo) * 0.15);
  lo -= pad; hi += pad;
  const x = (d: string) => padL + ((new Date(d).getTime() - t0) / span) * (W - padL - padR);
  const y = (v: number) => padT + (1 - (v - lo) / (hi - lo)) * (H - padT - padB);
  const trend = points.map((p, i) => `${i ? "L" : "M"}${x(p.date).toFixed(1)} ${y(p.trend_kg).toFixed(1)}`).join(" ");
  return (
    <svg className="trend-chart" viewBox={`0 0 ${W} ${H}`} role="img"
      aria-label={numbers ? `Weight trend from ${kg(points[0].trend_kg)} to ${kg(points[points.length - 1].trend_kg)} kg` : "Weight trend"}>
      {numbers && [hi - pad, lo + pad].map((v) => (
        <g key={v}>
          <line x1={padL} x2={W - padR} y1={y(v)} y2={y(v)} className="trend-chart__grid" />
          <text x={padL - 4} y={y(v) + 3} textAnchor="end" className="trend-chart__label">{v.toFixed(1)}</text>
        </g>
      ))}
      {goal != null && goal > lo && goal < hi && (
        <g>
          <line x1={padL} x2={W - padR} y1={y(goal)} y2={y(goal)} className="trend-chart__goal" />
          <text x={W - padR} y={y(goal) - 4} textAnchor="end" className="trend-chart__label gold">goal</text>
        </g>
      )}
      {numbers && points.map((p) => <circle key={p.date} cx={x(p.date)} cy={y(p.weight_kg)} r={2.2} className="trend-chart__dot" />)}
      <path d={trend} className="trend-chart__line" />
      <text x={padL} y={H - 4} className="trend-chart__label">{shortDate(points[0].date)}</text>
      <text x={W - padR} y={H - 4} textAnchor="end" className="trend-chart__label">{shortDate(points[points.length - 1].date)}</text>
    </svg>
  );
}

const DAY_ICON: Record<Fuel["day_type"], string> = {
  boss: "flame", load: "flame", quality: "bolt", easy: "k_easy", strength: "k_strength", rest: "heart",
};

export function FuelCard({ fuel, compact = false }: { fuel: Fuel; compact?: boolean }) {
  const juno = CREW.juno;
  const fuelDay = fuel.deficit_kcal === 0;
  return (
    <section className={`holo stack fuel-card${fuelDay ? " fuel-card--fuel" : ""}`}>
      <div className="row row--between">
        <span className="label">Galley · fuel plan</span>
        <span className={`chip${fuelDay ? " chip--gold" : ""}`}><Icon name={DAY_ICON[fuel.day_type] ?? "heart"} size={14} /> {fuelDay ? "Fuel day" : "Trim day"}</span>
      </div>
      <b>{fuel.headline}{fuel.mission_title ? ` · ${fuel.mission_title}` : ""}</b>
      <div className="grid-3 fuel-stats">
        <div className="stat"><span className="stat__value">{fuel.target_kcal.toLocaleString()}</span><span className="stat__label">kcal today</span></div>
        <div className="stat"><span className="stat__value">{fuel.protein_g} g</span><span className="stat__label">protein</span></div>
        <div className="stat"><span className="stat__value">{fuel.carbs_g[0]}–{fuel.carbs_g[1]} g</span><span className="stat__label">carbs</span></div>
      </div>
      <p className="small dim">
        {fuel.deficit_kcal > 0
          ? `Includes a gentle ${fuel.deficit_kcal} kcal deficit. ${fuel.exercise_kcal > 0 ? `Training burns about ${fuel.exercise_kcal} kcal today.` : "No training to fuel today."}`
          : fuel.deficit_paused}
        {!fuel.precise && " Add your height and birth year in Settings for a more accurate estimate."}
      </p>
      {!compact && (
        <div className="row" style={{ alignItems: "flex-start" }}>
          <Portrait c={juno} size={44} />
          <ul className="fuel-tips grow">
            {fuel.tips.map((t) => <li key={t} className="small">{t}</li>)}
          </ul>
        </div>
      )}
    </section>
  );
}

/** Compact weight + fuel summary for the command deck. */
export function BodyDashCard({ body }: { body: BodyCard }) {
  const numbers = body.settings.display === "numbers";
  return (
    <section className="holo stack">
      <div className="row row--between">
        <span className="label">Weight journey</span>
        <Link to="/body" className="linkish small">Open <Icon name="chevronRight" size={14} /></Link>
      </div>
      {body.latest ? (
        <>
          <div className="row" style={{ alignItems: "baseline", gap: 12 }}>
            {numbers ? (
              <b className="body-big">{kg(body.trend_kg)} <span className="small dim">kg trend</span></b>
            ) : (
              <b className="body-big">{trendWord(body.weekly_rate_kg)}</b>
            )}
            {numbers && <span className="small dim">{rateLabel(body.weekly_rate_kg)}</span>}
          </div>
          {body.points.length > 1 && <TrendChart points={body.points} goal={numbers ? body.goal?.weight_kg : null} numbers={false} height={70} />}
          {numbers && body.goal && !body.goal.reached && (
            <p className="small dim">{kg(body.goal.to_go_kg)} kg to your goal{body.goal.projected_date ? `, around ${shortDate(body.goal.projected_date)}` : ""}.</p>
          )}
          {body.stale && <p className="small gold">No weigh-in for two weeks: step on the scale when you can.</p>}
        </>
      ) : (
        <Link to="/body" className="btn btn--ghost btn--block"><Icon name="plus" size={18} /> Log your first weigh-in</Link>
      )}
      {body.warnings.map((w) => <p key={w} className="small gold">{w}</p>)}
      {body.fuel && (
        <div className="row small">
          <Icon name={body.fuel.deficit_kcal === 0 ? "flame" : "heart"} size={16} />
          <span className="grow">{body.fuel.headline}: <b>{body.fuel.target_kcal.toLocaleString()} kcal</b>, {body.fuel.protein_g} g protein</span>
        </div>
      )}
    </section>
  );
}

export function SessionCard({ s }: { s: SessionSuggestion }) {
  const leader = CREW[s.routine.leader] ?? CREW.bx42;
  const forge = s.routine.program === "forge";
  const qs = new URLSearchParams();
  if (s.routine.level && !forge) qs.set("level", String(s.routine.level));
  if (s.workout_id) qs.set("workout", s.workout_id);
  return (
    <section className="holo stack">
      <div className="row row--between">
        <span className="label">{forge ? "The Forge" : s.routine.kind === "strength" ? "Droid maintenance" : "Mobility"} · {s.reason}</span>
        <span className="small dim">{s.routine.minutes} min{s.routine.level ? ` · level ${s.routine.level}` : ""}</span>
      </div>
      <div className="row" style={{ alignItems: "flex-start" }}>
        <Portrait c={leader} size={44} />
        <div className="grow">
          <b>{s.routine.name}</b>
          <p className="small dim">{s.routine.summary}</p>
        </div>
      </div>
      <Link to={`${forge ? "/forge/session" : "/sessions"}/${s.routine.code}?${qs}`} className="btn btn--primary btn--block"><Icon name="play" size={18} /> Start guided session</Link>
    </section>
  );
}
