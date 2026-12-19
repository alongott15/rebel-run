/** Heat-aware run timing: the dashboard heat card and the city picker. */
import { useEffect, useState } from "react";
import { Link } from "react-router";
import { errorMessage } from "../lib/api";
import { adviceDay, HEAT_LABEL, searchPlaces, useSetWeatherLocation, useWeather } from "../lib/extras";
import type { Attribution, WeatherDay, WeatherPlace } from "../lib/types";
import { Icon } from "./Icon";
import { useToast } from "./ui";

const LEVEL_CHIP = { ok: "chip--ok", warm: "chip--gold", hot: "chip--warn", danger: "chip--danger" } as const;

export function AttributionLine({ a }: { a?: Attribution }) {
  return (
    <p className="tiny faint">
      Weather data by{" "}
      <a href={a?.url ?? "https://open-meteo.com/"} target="_blank" rel="noopener noreferrer">{a?.name ?? "Open-Meteo.com"}</a>
    </p>
  );
}

/** Feels-like temperature per hour, coloured by heat band, with the suggested window outlined. */
export function HeatStrip({ day, from, to }: { day: WeatherDay; from?: number; to?: number }) {
  const hours = day.hours.filter((h) => h.hour <= 21);
  return (
    <div className="heat-strip" role="img"
      aria-label={`Feels-like temperatures from ${hours[0]?.hour ?? 5}:00 to ${hours[hours.length - 1]?.hour ?? 21}:00`}>
      {hours.map((h) => {
        const band = h.feels < 24 ? "ok" : h.feels < 28 ? "warm" : h.feels < 32 ? "hot" : "danger";
        const inWindow = from != null && to != null && h.hour >= from && h.hour < to;
        return (
          <span key={h.hour} className={`heat-strip__cell is-${band}${inWindow ? " is-window" : ""}`}>
            <b className="num">{Math.round(h.feels)}°</b>
            <i>{h.hour % 3 === 0 ? String(h.hour).padStart(2, "0") : ""}</i>
          </span>
        );
      })}
    </div>
  );
}

export function HeatCard({ city, today }: { city: string; today: string }) {
  const { data, isLoading, error, refetch } = useWeather(true);
  const a = data?.advice;
  const day = a ? data?.days.find((d) => d.date === a.date) : undefined;
  return (
    <section className="holo stack heat-card">
      <div className="row row--between">
        <span className="label row" style={{ gap: 6 }}><Icon name="sun" size={14} /> Run timing · {city}</span>
        <Link to="/settings#weather" className="small">Change</Link>
      </div>
      {isLoading && <p className="small dim">Checking the skies…</p>}
      {error && (
        <div className="row">
          <p className="small dim grow">{errorMessage(error)}</p>
          <button className="btn btn--ghost btn--sm" onClick={() => refetch()}>Retry</button>
        </div>
      )}
      {data && !a && <p className="small dim">No forecast window left for today or tomorrow.</p>}
      {a && (
        <>
          <div className="row" style={{ alignItems: "flex-start" }}>
            <div className="grow">
              <h3>
                {a.mission ? `${a.mission.title}, ${adviceDay(a.date, today)}` : `Best time to run ${adviceDay(a.date, today)}`}
              </h3>
              <p className="small">
                <b className="num">{a.window.start}–{a.window.end}</b>
                <span className="dim"> · feels like {Math.round(a.window.feels_max)}°C{a.window.uv_max >= 3 ? ` · UV ${Math.round(a.window.uv_max)}` : ""}</span>
              </p>
            </div>
            <span className={`chip ${LEVEL_CHIP[a.level]}`}>{HEAT_LABEL[a.level]}</span>
          </div>
          {day && <HeatStrip day={day} from={a.window.start_hour} to={a.window.start_hour + Math.max(1, Math.ceil(a.minutes / 60))} />}
          <ul className="small bullet-list">
            {a.tips.map((t) => <li key={t}>{t}</li>)}
          </ul>
          <p className="tiny dim">Sunrise {a.sunrise} · sunset {a.sunset} · about {a.minutes} min out</p>
        </>
      )}
      <AttributionLine a={data?.attribution} />
    </section>
  );
}

/** Pick a city (never GPS). Only its rounded coordinates are stored and sent to the weather service. */
export function CityPicker({ current }: { current: string | null }) {
  const [q, setQ] = useState("");
  const [results, setResults] = useState<WeatherPlace[] | null>(null);
  const [searchError, setSearchError] = useState<string | null>(null);
  const setLocation = useSetWeatherLocation();
  const toast = useToast();

  useEffect(() => {
    const term = q.trim();
    if (term.length < 2) {
      setResults(null);
      setSearchError(null);
      return;
    }
    const ctrl = new AbortController();
    const t = window.setTimeout(() => {
      searchPlaces(term, ctrl.signal)
        .then((r) => { setResults(r); setSearchError(null); })
        .catch((e) => { if ((e as Error).name !== "AbortError") setSearchError(errorMessage(e)); });
    }, 350);
    return () => { ctrl.abort(); window.clearTimeout(t); };
  }, [q]);

  function choose(p: WeatherPlace) {
    setLocation.mutate({ name: p.name, lat: p.lat, lon: p.lon }, {
      onSuccess: () => { toast(`Run timing set for ${p.name}.`); setQ(""); setResults(null); },
      onError: (e) => toast(errorMessage(e), "error"),
    });
  }

  return (
    <section className="holo stack" id="weather">
      <span className="label">Heat-aware run timing</span>
      <p className="small dim">
        Pick your city and the dashboard suggests the coolest window for your next run, with heat, UV and darkness tips.
        Only the city is stored (rounded to about 1 km); your location is never read.
      </p>
      {current && (
        <div className="row row--between">
          <span className="small row" style={{ gap: 6 }}><Icon name="sun" size={14} /> <b>{current}</b></span>
          <button className="linkish small" disabled={setLocation.isPending}
            onClick={() => setLocation.mutate(null, { onSuccess: () => toast("Run timing turned off.") })}>Turn off</button>
        </div>
      )}
      <input className="input" type="search" inputMode="search" autoComplete="off" maxLength={60}
        placeholder={current ? "Search another city" : "Search a city, e.g. Tel Aviv"} aria-label="City"
        value={q} onChange={(e) => setQ(e.target.value)} />
      {searchError && <p className="small" role="alert">{searchError}</p>}
      {results && results.length === 0 && <p className="small dim">No places found.</p>}
      {results && results.length > 0 && (
        <div className="list">
          {results.map((p) => (
            <button key={`${p.lat},${p.lon}`} className="list-row city-option" onClick={() => choose(p)} disabled={setLocation.isPending}>
              <span className="grow"><b>{p.name}</b><span className="tiny dim" style={{ display: "block" }}>{p.region}</span></span>
              <Icon name="chevronRight" size={16} className="faint" />
            </button>
          ))}
        </div>
      )}
      <AttributionLine />
    </section>
  );
}
