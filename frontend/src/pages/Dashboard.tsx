import { useState } from "react";
import { Link, useNavigate } from "react-router";
import { useUser } from "../auth/AuthContext";
import { useDashboard, usePatchMission, useStorySeen } from "../lib/queries";
import { nextStoryEvent, PLANET_CAST } from "../lib/crew";
import { dailyTip, droidMessage } from "../lib/droid";
import { addDays, DAY_NAMES, dist, distLabel, greeting, KIND_LABEL, missionTarget, relativeDay } from "../lib/format";
import { errorMessage } from "../lib/api";
import { isIOS, isStandalone } from "../lib/platform";
import type { Dashboard as DashboardData, Mission, Units } from "../lib/types";
import { BladeBar } from "../components/BladeBar";
import { DroidBot, Emblem, Planet } from "../components/Art";
import { HeatGauge } from "../components/Charts";
import { Icon, KindIcon } from "../components/Icon";
import { ErrorPanel, Loading, useToast } from "../components/ui";
import { AllyTip, BossCard, Transmission } from "../components/Story";
import { MedBayCard } from "../components/MedBay";
import { BodyDashCard, SessionCard } from "../components/Body";
import { ForgeMissionCard, ForgeTeaser, StepsCard } from "../components/Forge";
import { isForgeMission } from "../lib/forge";
import { ReportCard } from "../components/Report";
import { HeatCard } from "../components/Weather";

export function Dashboard() {
  const user = useUser();
  const { data, isLoading, error, refetch } = useDashboard();
  const storySeen = useStorySeen();
  const [acked, setAcked] = useState<string[]>([]);
  if (isLoading) return <Loading />;
  if (error || !data) return <main className="page"><ErrorPanel message={errorMessage(error)} onRetry={() => refetch()} /></main>;
  const units = user.profile.units;
  const g = data.game;
  const bodyweight = data.focus === "bodyweight";
  const runToday = data.today_missions.find((m) => m.kind !== "strength" && m.kind !== "trial");
  const forgeToday = data.today_missions.filter(isForgeMission);
  const strengthToday = data.today_missions.find((m) => m.kind === "strength" && !isForgeMission(m));
  // Story transmissions wait until the opening crawl has been seen.
  const story = user.profile.intro_seen
    ? nextStoryEvent(data, [...user.profile.story_seen, ...acked], user.display_name)
    : null;

  return (
    <main className="page">
      {story && (
        <Transmission
          key={story.code}
          event={story}
          onDone={() => {
            setAcked((a) => [...a, story.code]);
            storySeen.mutate(story.code);
          }}
        />
      )}
      <header className="topbar">
        <div className="stack stack--sm" style={{ gap: 2 }}>
          <span className="label">{greeting()}</span>
          <h1 className="dash-name">{user.display_name}</h1>
          <span className="chip chip--gold dash-title">{data.loadout.title_name}</span>
        </div>
        <Link to="/settings" className="avatar-btn" aria-label="Pilot settings"><Icon name="user" /></Link>
      </header>

      {!isStandalone() && isIOS() && <InstallHint />}

      <div className="droid">
        <DroidBot mood={g.heat.level === "hot" || data.recovery.today?.level === "red" ? "alert" : "idle"} skin={data.loadout.droid} />
        <div className="droid__bubble">
          <div className="droid__name">BX-42</div>
          {droidMessage(data, user.display_name)}
        </div>
      </div>

      {data.report && !data.report.seen && <ReportCard r={data.report} />}

      {forgeToday.map((m) => (
        <ForgeMissionCard key={m.id} m={m} today={data.today}
          routine={data.session_suggestion?.workout_id === m.id ? data.session_suggestion.routine : null} />
      ))}
      {runToday ? (
        <TodayCard m={runToday} units={units} planetColor={data.plan?.planet.color} />
      ) : !forgeToday.length && (
        <RestCard next={data.next_mission} units={units} today={data.today} bodyweight={bodyweight} />
      )}
      {strengthToday && <StrengthCard m={strengthToday} />}
      {data.weather && <HeatCard city={data.weather.name} today={data.today} />}

      {(bodyweight || data.steps) && <StepsCard s={data.steps} today={data.today} />}
      <MedBayCard recovery={data.recovery} todayRun={runToday} />
      {data.body && <BodyDashCard body={data.body} />}
      {data.session_suggestion && !forgeToday.some((m) => m.id === data.session_suggestion?.workout_id) && <SessionCard s={data.session_suggestion} />}

      <WeekPanel data={data} units={units} />
      {data.report?.seen && <ReportCard r={data.report} />}
      {!bodyweight && <ForgeTeaser />}

      <section className="holo stack">
        <div className="row row--between">
          <div className="stack stack--sm" style={{ gap: 0 }}>
            <span className="label">Rank</span>
            <h2 className={g.legend ? "gold" : ""}>{g.rank.name}</h2>
          </div>
          <div className="streak" title="Weeks in a row with at least 80% of missions done">
            <Icon name="flame" size={22} />
            <div>
              <b className="num">{g.streak.current}</b>
              <span className="tiny dim"> wk streak</span>
            </div>
          </div>
        </div>
        <BladeBar value={g.rank.progress} gold label="Progress to next rank" />
        <div className="row row--between tiny dim">
          <span className="num">{g.xp.toLocaleString()} XP</span>
          <span>{g.rank.next_name ? `${(g.rank.next_threshold! - g.xp).toLocaleString()} XP to ${g.rank.next_name}` : "Highest rank reached"}</span>
        </div>
        <Link to="/galaxy?tab=hangar" className="row row--between hangar-link">
          <span className="credits"><Icon name="star" size={15} /> <b className="num">{g.credits.balance.toLocaleString()}</b> credits</span>
          <span className="small">Hangar →</span>
        </Link>
      </section>

      <div className="grid-2">
        <section className="holo holo--flat stat">
          <span className="stat__value">{dist(g.totals.km, units, 0)}<small>{distLabel(units)}</small></span>
          <span className="stat__label">Parsecs travelled</span>
        </section>
        <section className="holo holo--flat stat">
          {data.plan ? (
            <>
              <span className="stat__value gold">{Math.max(0, data.plan.days_to_race)}<small>days</small></span>
              <span className="stat__label">To {data.plan.race_name || "race day"}</span>
            </>
          ) : (
            <>
              <span className="stat__value">{g.totals.runs}</span>
              <span className="stat__label">Runs logged</span>
            </>
          )}
        </section>
      </div>

      <section className="holo"><HeatGauge heat={g.heat} units={units} /></section>

      {g.recent_unlocks.length > 0 && (
        <section className="holo stack">
          <div className="row row--between">
            <span className="label">Recent achievements</span>
            <Link to="/galaxy" className="small">{g.achievements_unlocked}/{g.achievements_total}</Link>
          </div>
          <div className="badge-strip">
            {g.recent_unlocks.map((a) => (
              <div key={a.code} className="badge-mini">
                <Emblem a={a} size={52} />
                <span className="tiny">{a.name}</span>
              </div>
            ))}
          </div>
        </section>
      )}

      {data.plan && (
        <Link to={data.plan.planet.code === "forge" ? "/forge" : "/galaxy"} className="holo row planet-teaser">
          <Planet code={data.plan.planet.code} color={data.plan.planet.color} size={56} glow />
          <div className="grow">
            <span className="label">{data.plan.planet.code === "forge" ? "Bodyweight program" : data.plan.week_index ? `Week ${data.plan.week_index} of ${data.plan.weeks}` : "Launch prep"} · {data.plan.planet.biome}</span>
            <h3>{data.plan.planet.name}</h3>
            <p className="small dim clamp-2">{data.plan.planet.lore}</p>
          </div>
          <Icon name="chevronRight" className="faint" />
        </Link>
      )}

      <AllyTip planet={data.plan?.planet.code} tip={dailyTip(data.today)} name={user.display_name} />
    </main>
  );
}

function TodayCard({ m, units, planetColor }: { m: Mission; units: Units; planetColor?: string }) {
  const nav = useNavigate();
  const done = m.status === "completed" || m.status === "partial";
  const boss = m.kind === "long" || m.kind === "race";
  return (
    <section className={`holo holo--hud holo--accent today-card${boss ? " is-boss" : ""}`} style={{ ["--planet" as string]: planetColor }}>
      <div className="row row--between">
        <span className="label">{done ? "Today · mission complete" : "Today's mission"}</span>
        <span className="chip chip--gold">+{m.xp} XP</span>
      </div>
      <div className="row" style={{ alignItems: "flex-start" }}>
        <div className="today-card__icon"><KindIcon kind={m.kind} size={28} /></div>
        <div className="grow">
          <h2>{m.title}</h2>
          <p className="dim small">{KIND_LABEL[m.kind]} · {missionTarget(m, units)}</p>
        </div>
      </div>
      <p className="small briefing">{m.briefing}</p>
      {boss && !done && PLANET_CAST[m.planet] && <BossCard planet={m.planet} compact />}
      {done ? (
        <div className="row">
          <span className="chip chip--ok"><Icon name="check" size={14} /> {m.status === "completed" ? "Complete" : "Partial"}</span>
          {m.run && <Link to={`/logbook/${m.run.id}`} className="small">{dist(m.run.distance_km, units)} {distLabel(units)} logged →</Link>}
        </div>
      ) : (
        <div className="row">
          <button className="btn btn--primary grow" onClick={() => nav(`/run?mission=${m.id}`)}><Icon name="launch" /> Launch</button>
          <button className="btn btn--ghost" onClick={() => nav(`/missions/${m.id}`)} aria-label="Mission details"><Icon name="info" /></button>
        </div>
      )}
    </section>
  );
}

function RestCard({ next, units, today, bodyweight }: { next: Mission | null; units: Units; today: string; bodyweight: boolean }) {
  return (
    <section className="holo holo--hud stack">
      <span className="label">Today</span>
      <h2>Med-bay day</h2>
      <p className="small dim">
        {bodyweight
          ? "No session today. Muscles grow on rest days: get your steps in, stretch, hydrate, sleep."
          : "No running mission today. Recovery is where fitness is built — walk, stretch, hydrate, sleep."}
      </p>
      {next && (
        <Link to={`/missions/${next.id}`} className="mission-row">
          <div className="mission-row__icon blade-text"><KindIcon kind={next.kind} /></div>
          <div className="grow">
            <div style={{ fontWeight: 600 }}>Next: {next.title}</div>
            <div className="small dim">{relativeDay(next.date, today)} · {missionTarget(next, units)}</div>
          </div>
          <Icon name="chevronRight" className="faint" />
        </Link>
      )}
      <Link to="/log" className="small">Ran anyway? Log a free run →</Link>
    </section>
  );
}

function StrengthCard({ m }: { m: Mission }) {
  const patch = usePatchMission();
  const toast = useToast();
  const done = m.status === "done";
  return (
    <section className="holo holo--flat row">
      <div className="mission-row__icon blade-text"><KindIcon kind="strength" /></div>
      <div className="grow">
        <b>{m.title}</b>
        <div className="small dim">~20 min strength · +{m.xp} XP</div>
      </div>
      <Link to={`/missions/${m.id}`} className="btn btn--ghost btn--sm">Routine</Link>
      <button
        className={`btn btn--sm ${done ? "btn--ghost" : "btn--primary"}`}
        disabled={patch.isPending}
        onClick={() => patch.mutate({ id: m.id, status: done ? "planned" : "done" }, {
          onSuccess: () => toast(done ? "Marked as not done." : "Droid maintenance complete. +30 XP"),
          onError: (e) => toast(errorMessage(e), "error"),
        })}
      >
        {done ? "Undo" : "Done"}
      </button>
    </section>
  );
}

function WeekPanel({ data, units }: { data: DashboardData; units: Units }) {
  const w = data.week;
  const bodyweight = data.focus === "bodyweight";
  const byDay = DAY_NAMES.map((_, i) => {
    const date = addDays(w.start, i);
    return { date, missions: w.missions.filter((m) => m.date === date && (m.kind !== "strength" || (bodyweight && isForgeMission(m)))) };
  });
  const runsDone = w.missions.filter((m) => m.kind !== "strength" && m.kind !== "trial" && (m.status === "completed" || m.status === "partial")).length;
  const done = runsDone + (bodyweight ? w.forge_done : 0);
  const total = w.run_missions + (bodyweight ? w.forge_planned : 0);
  return (
    <section className="holo stack">
      <div className="row row--between">
        <span className="label">This week's sector</span>
        <span className="small dim num">{done}/{total} missions</span>
      </div>
      <BladeBar value={w.score} label="Weekly mission progress" />
      <div className="week-dots">
        {byDay.map((d, i) => {
          const m = d.missions.find((x) => isForgeMission(x)) ?? d.missions[0];
          const status = m ? m.status : "rest";
          const isToday = d.date === data.today;
          return (
            <Link key={d.date} to={m ? `/missions/${m.id}` : "/missions"} className={`week-dot${isToday ? " is-today" : ""}`} aria-label={`${DAY_NAMES[i]}: ${m ? `${m.title}, ${status}` : "rest"}`}>
              <div className={`pip ${status}`}>
                {m ? (status === "completed" || status === "partial" || status === "done" ? <Icon name="check" size={16} /> : <KindIcon kind={m.kind} size={16} />) : <span className="faint">·</span>}
              </div>
              <span>{DAY_NAMES[i].slice(0, 2)}</span>
            </Link>
          );
        })}
      </div>
      <div className="row row--between small dim">
        {w.km_planned > 0 || !bodyweight
          ? <span><b className="num" style={{ color: "var(--text)" }}>{dist(w.km_done, units)}</b> / {dist(w.km_planned, units)} {distLabel(units)}</span>
          : <span><b className="num" style={{ color: "var(--text)" }}>{w.forge_done}</b> / {w.forge_planned} Forge · <b className="num" style={{ color: "var(--text)" }}>{runsDone}</b> / {w.run_missions} runs</span>}
        <Link to="/missions">Full flight plan →</Link>
      </div>
    </section>
  );
}

function InstallHint() {
  const [dismissed, setDismissed] = useState(() => {
    try {
      return localStorage.getItem("rebelrun-install-dismissed") === "1";
    } catch {
      return false;
    }
  });
  if (dismissed) return null;
  return (
    <section className="holo holo--flat row install-hint">
      <Icon name="share" className="blade-text" />
      <p className="small grow">
        Install Rebel Run: tap <b>Share</b> then <b>Add to Home Screen</b> for full-screen runs and offline mode.
      </p>
      <button className="btn btn--icon btn--ghost" aria-label="Dismiss" onClick={() => {
        try { localStorage.setItem("rebelrun-install-dismissed", "1"); } catch { /* storage unavailable */ }
        setDismissed(true);
      }}>
        <Icon name="x" size={18} />
      </button>
    </section>
  );
}
