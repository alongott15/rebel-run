import { useEffect, useState } from "react";
import { CREW, fill, metCharacters, PLANET_CAST, type Character, type StoryEvent } from "../lib/crew";
import { playLine, playLines, stopSpeech } from "../lib/audio";
import { prefersReducedMotion } from "../lib/platform";
import type { PlanetState } from "../lib/types";
import { Icon } from "./Icon";
import { Portrait } from "./Portrait";
import { Modal } from "./ui";

const PLANET_NAME: Record<string, string> = {
  dunerra: "Dunerra", glacivar: "Glacivar", verdalis: "Verdalis", pyrrhos: "Pyrrhos", nimbara: "Nimbara", aurelia: "Aurelia Prime",
  forge: "The Forge",
};

function useTypewriter(text: string, speedMs = 22) {
  const [n, setN] = useState(prefersReducedMotion() ? text.length : 0);
  useEffect(() => {
    if (prefersReducedMotion()) { setN(text.length); return; }
    setN(0);
    const id = window.setInterval(() => setN((v) => (v >= text.length ? v : v + 2)), speedMs);
    return () => window.clearInterval(id);
  }, [text, speedMs]);
  return { shown: text.slice(0, n), done: n >= text.length, finish: () => setN(text.length) };
}

/** An incoming story transmission from a character, with the Dominion's intercepted reply. */
export function Transmission({ event, onDone }: { event: StoryEvent; onDone: () => void }) {
  const { shown, done, finish } = useTypewriter(event.text);
  useEffect(() => () => stopSpeech(), []);
  const play = () => {
    finish();
    playLines([
      { text: event.text, voice: event.speaker.voice },
      ...(event.intercept ? [{ text: event.intercept.text, voice: event.intercept.speaker.voice }] : []),
    ]);
  };
  return (
    <Modal open label="Incoming transmission" center onClose={undefined}>
      <div className="transmission" onClick={finish}>
        <span className="label transmission__kicker"><i className="rec-dot" /> {event.kicker}</span>
        <div className="row" style={{ alignItems: "center" }}>
          <div className="holo-flicker"><Portrait c={event.speaker} size={84} /></div>
          <div className="grow">
            <h2>{event.speaker.name}</h2>
            <span className="small dim">{event.speaker.role}</span>
          </div>
        </div>
        <p className="transmission__text" aria-live="polite">{shown}{!done && <span className="caret" />}</p>
        {event.intercept && done && (
          <div className="intercept">
            <Portrait c={event.intercept.speaker} size={40} />
            <div className="grow">
              <span className="label" style={{ color: "#ff8f9a" }}>Dominion intercept · {event.intercept.speaker.name}</span>
              <p className="small">“{event.intercept.text}”</p>
            </div>
          </div>
        )}
        <div className="grid-2">
          <button className="btn btn--ghost" onClick={(e) => { e.stopPropagation(); play(); }}><Icon name="volume" size={18} /> Play</button>
          <button className="btn btn--primary" onClick={(e) => { e.stopPropagation(); stopSpeech(); onDone(); }}>Acknowledge</button>
        </div>
      </div>
    </Modal>
  );
}

/** Boss encounter banner for long-run missions. */
export function BossCard({ planet, compact = false }: { planet: string; compact?: boolean }) {
  const cast = PLANET_CAST[planet];
  if (!cast) return null;
  const boss = CREW[cast.boss];
  return (
    <section className={`boss-card${compact ? " boss-card--compact" : ""}`}>
      <Portrait c={boss} size={compact ? 46 : 64} />
      <div className="grow">
        <span className="label" style={{ color: "#ff8f9a" }}>Boss encounter</span>
        <b>{boss.name}</b>
        {!compact && <p className="small boss-card__quote">“{boss.intro}”</p>}
      </div>
      {!compact && (
        <button className="btn btn--icon btn--ghost" aria-label={`Hear ${boss.name}`} onClick={() => playLine(boss.intro ?? boss.quote, boss.voice)}>
          <Icon name="volume" size={18} />
        </button>
      )}
    </section>
  );
}

/** A tip delivered by the current planet's rebel ally. */
export function AllyTip({ planet, tip, name }: { planet: string | undefined; tip: string; name: string }) {
  const ally = CREW[(planet && PLANET_CAST[planet]?.ally) || "bx42"];
  return (
    <section className="holo holo--flat row ally-tip" style={{ alignItems: "flex-start" }}>
      <Portrait c={ally} size={46} />
      <div className="grow">
        <span className="label">{ally.name} · tip of the day</span>
        <p className="small" style={{ marginTop: 2 }}>{fill(tip, name)}</p>
      </div>
    </section>
  );
}

const ORDER = ["bx42", "vela", "sabo", "grusk", "kiri", "ysolde", "tamsin", "warden9", "dax", "vorrhal", "seraphine", "tempest", "vane"];

export function CrewView({ planets, seen }: { planets: PlanetState[]; seen: string[] }) {
  const [open, setOpen] = useState<Character | null>(null);
  const reached = new Set(planets.filter((p) => ["active", "liberated", "visited"].includes(p.status)).map((p) => p.code));
  const met = metCharacters(reached, seen);
  return (
    <div className="stack">
      <p className="small dim">
        Everyone you meet on the road to Aurelia Prime. New allies and bosses appear as you reach each planet.
      </p>
      <div className="crew-grid">
        {ORDER.map((code) => {
          const c = CREW[code];
          const known = met.has(code);
          return (
            <button key={code} className={`crew-card ${c.faction}${known ? "" : " is-unknown"}`} onClick={() => known && setOpen(c)} disabled={!known}>
              <Portrait c={c} size={72} dim={!known} />
              <b className="small">{known ? c.name : "Unknown"}</b>
              <span className="tiny dim">{known ? c.role : `Appears on ${PLANET_NAME[c.planet ?? ""] ?? "a far planet"}`}</span>
              {known && <span className={`chip ${c.faction === "dominion" ? "chip--danger" : c.faction === "droid" ? "chip--blade" : "chip--gold"}`}>
                {c.faction === "dominion" ? "Dominion" : c.faction === "droid" ? "Droid" : "Rebel"}
              </span>}
            </button>
          );
        })}
      </div>
      <Modal open={!!open} onClose={() => { stopSpeech(); setOpen(null); }} label="Character">
        {open && (
          <div className="stack" style={{ alignItems: "center", textAlign: "center" }}>
            <div className="holo-flicker"><Portrait c={open} size={120} /></div>
            <div>
              <h2>{open.name}</h2>
              <span className="small dim">{open.role}{open.planet ? ` · ${PLANET_NAME[open.planet]}` : ""}</span>
            </div>
            <p className="small">{open.bio}</p>
            <p className="briefing">“{open.quote}”</p>
            <button className="btn btn--ghost btn--block" onClick={() => playLine(open.quote, open.voice)}><Icon name="volume" size={18} /> Hear {open.name.split(" ")[0]}</button>
          </div>
        )}
      </Modal>
    </div>
  );
}
