/** Dashboard card that announces the weekly mission report. */
import { Link } from "react-router";
import { CREW } from "../lib/crew";
import { weekRange } from "../lib/extras";
import type { ReportTeaser } from "../lib/types";
import { Icon } from "./Icon";
import { Portrait } from "./Portrait";

export function ReportCard({ r }: { r: ReportTeaser }) {
  const speaker = CREW[r.speaker] ?? CREW.vela;
  if (r.seen) {
    return (
      <Link to="/report" className="holo holo--flat row report-link">
        <Icon name="trophy" size={18} className="faint" />
        <span className="grow small">Weekly report · {weekRange(r.start, r.end)} · {r.headline}</span>
        <Icon name="chevronRight" size={16} className="faint" />
      </Link>
    );
  }
  return (
    <Link to="/report" className="holo holo--accent row report-card">
      <Portrait c={speaker} size={50} />
      <div className="grow">
        <span className="label">Incoming transmission · {weekRange(r.start, r.end)}</span>
        <h3>{r.headline}</h3>
        <p className="small dim">{speaker.name} has your weekly mission report.</p>
      </div>
      <Icon name="chevronRight" className="faint" />
    </Link>
  );
}
