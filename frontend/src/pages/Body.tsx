import { useState } from "react";
import { Link } from "react-router";
import { errorMessage } from "../lib/api";
import { kg, PACES, rateLabel, trendWord, useAddWeighIn, useBody, useDeleteWeighIn, useSaveBodySettings } from "../lib/body";
import { CREW } from "../lib/crew";
import { isoDate, shortDate } from "../lib/format";
import type { BodyState, Reward } from "../lib/types";
import { FuelCard, TrendChart } from "../components/Body";
import { Icon } from "../components/Icon";
import { Portrait } from "../components/Portrait";
import { ErrorPanel, Field, Loading, PageTitle, Segmented, TopBar, useToast } from "../components/ui";

function rewardToast(r: Reward | null | undefined): string | null {
  if (!r) return null;
  const parts = [];
  if (r.xp_gained > 0) parts.push(`+${r.xp_gained} XP`);
  for (const a of r.unlocked) parts.push(`Badge: ${a.name}`);
  return parts.length ? parts.join(" · ") : null;
}

export function Body() {
  const q = useBody();
  if (q.isLoading) return <Loading />;
  if (q.error || !q.data) return <ErrorPanel message={errorMessage(q.error)} onRetry={() => q.refetch()} />;
  return (
    <main className="page">
      <TopBar back="/" />
      <PageTitle kicker="Galley" title="Weight journey" />
      {q.data.settings.enabled ? <Journey data={q.data} /> : <Setup />}
    </main>
  );
}

/* ------------------------------------------------------------------ opt-in */

function Setup() {
  const save = useSaveBodySettings();
  const add = useAddWeighIn();
  const toast = useToast();
  const [height, setHeight] = useState("");
  const [year, setYear] = useState("");
  const [sex, setSex] = useState<"" | "female" | "male">("");
  const [weight, setWeight] = useState("");
  const [error, setError] = useState<string | null>(null);

  async function start() {
    setError(null);
    try {
      await save.mutateAsync({
        enabled: true,
        ...(height ? { height_cm: Number(height) } : {}),
        ...(year ? { birth_year: Number(year) } : {}),
        ...(sex ? { sex } : {}),
      });
      if (weight) await add.mutateAsync({ weight_kg: Number(weight.replace(",", ".")) });
      toast("Weight journey started. Fuel the hard days, courier.");
    } catch (e) {
      setError(errorMessage(e));
    }
  }

  return (
    <>
      <section className="holo holo--hud stack">
        <div className="row" style={{ alignItems: "flex-start" }}>
          <Portrait c={CREW.juno} size={56} />
          <div className="grow stack stack--sm">
            <b>{CREW.juno.name}</b>
            <p className="small">
              “Losing weight and building to a marathon pull against each other, so we do it my way: lose slowly
              and fuel the hard days.”
            </p>
          </div>
        </div>
        <ul className="small dim bullet-list">
          <li>A smoothed trend line ignores day-to-day water swings.</li>
          <li>Goals are paced at most 0.75 kg (or 1% of your weight) a week, never below a healthy weight for your height.</li>
          <li>A small deficit only on easy and rest days. Long runs, hard sessions, peak and taper weeks are fully fuelled.</li>
          <li>Rewards are for habits, never for kilos lost.</li>
        </ul>
        <p className="small dim">
          Private: only you see this, it never goes into the calendar feed, and it's included in your data export and
          account deletion. Not medical advice: check with your doctor before combining a calorie deficit with marathon training.
        </p>
      </section>

      <section className="holo stack">
        <span className="label">About you (optional, for accurate fuel targets)</span>
        <div className="grid-2">
          <Field label="Height (cm)">
            <input className="input" inputMode="numeric" value={height} onChange={(e) => setHeight(e.target.value)} placeholder="e.g. 178" />
          </Field>
          <Field label="Birth year">
            <input className="input" inputMode="numeric" value={year} onChange={(e) => setYear(e.target.value)} placeholder="e.g. 1992" />
          </Field>
        </div>
        <div className="field">
          <span>Sex (for the energy estimate)</span>
          <Segmented label="Sex" value={sex} onChange={setSex}
            options={[{ value: "", label: "Not set" }, { value: "female", label: "Female" }, { value: "male", label: "Male" }]} />
        </div>
        <Field label="Today's weight (kg)">
          <input className="input" inputMode="decimal" value={weight} onChange={(e) => setWeight(e.target.value)} placeholder="e.g. 82.4" />
        </Field>
        {error && <div className="form-error" role="alert">{error}</div>}
        <button className="btn btn--primary btn--block" disabled={save.isPending || add.isPending} onClick={start}>
          <Icon name="check" /> Start the weight journey
        </button>
      </section>
    </>
  );
}

/* ------------------------------------------------------------------ journey */

function Journey({ data }: { data: BodyState }) {
  const numbers = data.settings.display === "numbers";
  return (
    <>
      <WeighIn data={data} />
      {data.warnings.map((w) => (
        <section key={w} className="holo holo--flat row small"><Icon name="warning" size={18} className="gold" /><span>{w}</span></section>
      ))}
      <section className="holo stack">
        <div className="row row--between">
          <span className="label">Trend</span>
          <span className="small dim">{numbers ? rateLabel(data.weekly_rate_kg) : trendWord(data.weekly_rate_kg)}</span>
        </div>
        <TrendChart points={data.points} goal={data.goal?.weight_kg} numbers={numbers} />
        {numbers && data.trend_kg != null && (
          <div className="grid-3">
            <div className="stat"><span className="stat__value">{kg(data.trend_kg)}</span><span className="stat__label">trend kg</span></div>
            <div className="stat"><span className="stat__value">{kg(data.latest?.weight_kg)}</span><span className="stat__label">last weigh-in</span></div>
            <div className="stat"><span className="stat__value">{data.bmi ?? "—"}</span><span className="stat__label">BMI</span></div>
          </div>
        )}
      </section>
      <Goal data={data} />
      {data.fuel ? <FuelCard fuel={data.fuel} /> : (
        <section className="holo small dim">Log a weigh-in and Quartermaster Pell will plan today's fuel.</section>
      )}
      <Link to="/sessions" className="holo row" style={{ textDecoration: "none" }}>
        <Portrait c={CREW.bx42} size={44} />
        <div className="grow">
          <b>Training bay</b>
          <p className="small dim">Guided bodyweight strength and mobility sessions, no equipment needed.</p>
        </div>
        <Icon name="chevronRight" className="faint" />
      </Link>
      <History data={data} />
      <p className="small dim center">
        Display, height, birth year and sex are in <Link to="/settings">Settings</Link>.
      </p>
    </>
  );
}

function WeighIn({ data }: { data: BodyState }) {
  const add = useAddWeighIn();
  const toast = useToast();
  const today = isoDate(new Date());
  const [value, setValue] = useState("");
  const [day, setDay] = useState(today);
  const loggedToday = data.latest?.date === today;
  async function submit() {
    const w = Number(value.replace(",", "."));
    if (!(w >= 30 && w <= 300)) return toast("Enter your weight in kg.", "error");
    try {
      const r = await add.mutateAsync({ weight_kg: w, date: day });
      setValue("");
      toast(rewardToast(r.reward) ?? "Weigh-in saved.");
    } catch (e) {
      toast(errorMessage(e), "error");
    }
  }
  return (
    <section className="holo holo--hud stack">
      <div className="row row--between">
        <span className="label">Weigh-in</span>
        {loggedToday && <span className="chip chip--ok"><Icon name="check" size={14} /> Logged today</span>}
      </div>
      <div className="row">
        <input className="input grow" inputMode="decimal" aria-label="Weight in kg" placeholder="kg, e.g. 81.6"
          value={value} onChange={(e) => setValue(e.target.value)} onKeyDown={(e) => e.key === "Enter" && submit()} />
        <input className="input" type="date" aria-label="Date" value={day} max={today} onChange={(e) => setDay(e.target.value)} style={{ maxWidth: 150 }} />
      </div>
      <button className="btn btn--primary btn--block" disabled={add.isPending || !value} onClick={submit}>
        <Icon name="check" /> {loggedToday && day === today ? "Update today's weigh-in" : "Save weigh-in"}
      </button>
      <p className="small dim">Same time of day is best, e.g. after waking up. The trend smooths out the rest.</p>
    </section>
  );
}

function Goal({ data }: { data: BodyState }) {
  const save = useSaveBodySettings();
  const toast = useToast();
  const g = data.goal;
  const [editing, setEditing] = useState(false);
  const [target, setTarget] = useState(g ? String(g.weight_kg) : "");
  const [rate, setRate] = useState<number>(g?.rate_kg_week ?? 0.4);
  const [error, setError] = useState<string | null>(null);
  const paces = PACES.filter((p) => p <= data.max_rate_kg_week + 1e-9);
  const numbers = data.settings.display === "numbers";

  async function submit() {
    setError(null);
    try {
      await save.mutateAsync({ goal_weight_kg: Number(target.replace(",", ".")), goal_rate_kg_week: rate });
      setEditing(false);
      toast("New goal locked in. Slow and steady, courier.");
    } catch (e) {
      setError(errorMessage(e));
    }
  }

  if (!editing && g) {
    return (
      <section className="holo stack">
        <div className="row row--between">
          <span className="label">Goal</span>
          <button className="linkish small" onClick={() => setEditing(true)}>Change</button>
        </div>
        {g.reached ? (
          <b>Goal reached. The fuel plan has switched to maintenance.</b>
        ) : (
          <>
            {numbers ? (
              <b>{kg(g.weight_kg)} kg · {kg(g.to_go_kg)} kg to go</b>
            ) : <b>Heading for your goal</b>}
            <p className="small dim">
              Pace {g.rate_kg_week} kg a week on trim days{g.projected_date ? `, arriving around ${shortDate(g.projected_date)}` : ""}.
              Fuel days slow it down on purpose.
            </p>
          </>
        )}
      </section>
    );
  }
  return (
    <section className="holo stack">
      <span className="label">{g ? "Change goal" : "Set a goal (optional)"}</span>
      {data.trend_kg == null ? (
        <p className="small dim">Log a weigh-in first.</p>
      ) : (
        <>
          <Field label="Goal weight (kg)" hint={data.healthy_min_kg ? `Lowest healthy goal for your height: ${kg(data.healthy_min_kg)} kg.` : "Add your height in Settings to check the goal against a healthy weight."}>
            <input className="input" inputMode="decimal" value={target} onChange={(e) => setTarget(e.target.value)} />
          </Field>
          <div className="field">
            <span>Pace</span>
            <Segmented label="Pace" value={rate} onChange={setRate} options={paces.map((p) => ({ value: p, label: `${p} kg/wk` }))} />
            <span className="small dim">Slower is easier to keep up alongside marathon training.</span>
          </div>
          {error && <div className="form-error" role="alert">{error}</div>}
          <div className="grid-2">
            <button className="btn btn--primary" disabled={save.isPending || !target} onClick={submit}>Save goal</button>
            {g ? (
              <button className="btn btn--ghost" disabled={save.isPending}
                onClick={() => save.mutate({ goal_weight_kg: null }, { onSuccess: () => { setEditing(false); toast("Goal removed. Fuelling for training only."); } })}>
                Remove goal
              </button>
            ) : <span />}
          </div>
        </>
      )}
    </section>
  );
}

function History({ data }: { data: BodyState }) {
  const del = useDeleteWeighIn();
  const toast = useToast();
  if (!data.entries.length) return null;
  const numbers = data.settings.display === "numbers";
  return (
    <section className="holo stack">
      <span className="label">Recent weigh-ins</span>
      <ul className="plain-list">
        {data.entries.slice(0, 14).map((e) => (
          <li key={e.id} className="row row--between">
            <span>{shortDate(e.date)}{e.source === "health" && <span className="chip" style={{ marginLeft: 8 }}>Health</span>}</span>
            <span className="row">
              {numbers && <b>{kg(e.weight_kg)} kg</b>}
              <button className="icon-btn" aria-label={`Delete weigh-in from ${shortDate(e.date)}`}
                onClick={() => del.mutate(e.id, { onError: (err) => toast(errorMessage(err), "error") })}>
                <Icon name="trash" size={16} />
              </button>
            </span>
          </li>
        ))}
      </ul>
    </section>
  );
}
