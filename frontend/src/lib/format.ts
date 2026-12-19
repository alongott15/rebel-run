import type { MissionKind, Units } from "./types";

export const KM_PER_MI = 1.609344;
export const DAY_NAMES = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
export const DAY_NAMES_LONG = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

export function dist(km: number | null | undefined, units: Units, digits = 1): string {
  if (km == null) return "—";
  const v = units === "mi" ? km / KM_PER_MI : km;
  return v >= 100 ? v.toFixed(0) : v.toFixed(digits);
}

/** Like dist() but drops a trailing ".0" — for planned targets ("5 km", "12.5 km"). */
export function distShort(km: number | null | undefined, units: Units): string {
  return dist(km, units, 1).replace(/\.0$/, "");
}

export function distLabel(units: Units): string {
  return units === "mi" ? "mi" : "km";
}

export function toKm(value: number, units: Units): number {
  return units === "mi" ? value * KM_PER_MI : value;
}

/** h:mm:ss or m:ss */
export function clock(totalSec: number): string {
  const s = Math.max(0, Math.round(totalSec));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = s % 60;
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${String(sec).padStart(2, "0")}` : `${m}:${String(sec).padStart(2, "0")}`;
}

export function humanDuration(totalSec: number): string {
  const m = Math.round(totalSec / 60);
  if (m < 60) return `${m} min`;
  const h = Math.floor(m / 60);
  const rem = m % 60;
  return rem ? `${h} h ${rem} min` : `${h} h`;
}

/** Pace from seconds-per-km into the pilot's units, e.g. "6:12". */
export function pace(secPerKm: number | null | undefined, units: Units): string {
  if (!secPerKm || !isFinite(secPerKm) || secPerKm <= 0 || secPerKm > 3600) return "—:—";
  const v = units === "mi" ? secPerKm * KM_PER_MI : secPerKm;
  return clock(v);
}

export function paceLabel(units: Units): string {
  return units === "mi" ? "/mi" : "/km";
}

export function parseDate(iso: string): Date {
  const [y, m, d] = iso.slice(0, 10).split("-").map(Number);
  return new Date(y, m - 1, d);
}

export function weekdayIndex(iso: string): number {
  return (parseDate(iso).getDay() + 6) % 7;
}

export function shortDate(iso: string): string {
  return parseDate(iso).toLocaleDateString(undefined, { day: "numeric", month: "short" });
}

export function longDate(iso: string): string {
  return parseDate(iso).toLocaleDateString(undefined, { weekday: "long", day: "numeric", month: "long" });
}

export function isoDate(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

export function addDays(iso: string, n: number): string {
  const d = parseDate(iso);
  d.setDate(d.getDate() + n);
  return isoDate(d);
}

export function relativeDay(iso: string, todayIso: string): string {
  const diff = Math.round((parseDate(iso).getTime() - parseDate(todayIso).getTime()) / 86400000);
  if (diff === 0) return "Today";
  if (diff === 1) return "Tomorrow";
  if (diff === -1) return "Yesterday";
  if (diff > 1 && diff < 7) return DAY_NAMES_LONG[weekdayIndex(iso)];
  return shortDate(iso);
}

export const KIND_LABEL: Record<MissionKind, string> = {
  runwalk: "Run / walk",
  easy: "Easy run",
  strides: "Easy + strides",
  long: "Long run",
  tempo: "Tempo",
  intervals: "Intervals",
  fartlek: "Fartlek",
  hills: "Hills",
  shakeout: "Shakeout",
  race: "Race day",
  strength: "Strength",
  trial: "Fitness trial",
};

export function missionTarget(m: { target_distance_km: number | null; target_duration_sec: number | null; phase: string; kind: string }, units: Units): string {
  if (m.kind === "strength" || m.kind === "trial") return m.target_duration_sec ? humanDuration(m.target_duration_sec) : "";
  if (m.phase === "foundation" && m.target_duration_sec) {
    return `${humanDuration(m.target_duration_sec)}${m.target_distance_km ? ` · ≈${distShort(m.target_distance_km, units)} ${distLabel(units)}` : ""}`;
  }
  if (m.target_distance_km) return `${distShort(m.target_distance_km, units)} ${distLabel(units)}`;
  if (m.target_duration_sec) return humanDuration(m.target_duration_sec);
  return "";
}

export function greeting(): string {
  const h = new Date().getHours();
  if (h < 5) return "Late patrol";
  if (h < 12) return "Good morning";
  if (h < 18) return "Good afternoon";
  return "Good evening";
}

export function uuid(): string {
  if (crypto.randomUUID) return crypto.randomUUID();
  const b = crypto.getRandomValues(new Uint8Array(16));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  const h = [...b].map((x) => x.toString(16).padStart(2, "0")).join("");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}
