/** Original illustrated pieces: the BX-42 droid, planets and achievement emblems. */
import { useId, type ReactNode } from "react";
import type { Achievement } from "../lib/types";
import { Icon } from "./Icon";

export const DROID_SKINS: Record<string, { hi: string; mid: string; lo: string; eye?: string; trim: string; camo?: boolean }> = {
  classic: { hi: "#f4f6ff", mid: "#9aa4c4", lo: "#3a4160", trim: "#6c7594" },
  dune: { hi: "#f6dcb4", mid: "#c08a4e", lo: "#5c3b1e", eye: "#ffd166", trim: "#8a5a2b" },
  glacier: { hi: "#ffffff", mid: "#cfe6f5", lo: "#6f93b0", eye: "#8fdcff", trim: "#9cc3dc" },
  canopy: { hi: "#d6eccb", mid: "#5f8a4e", lo: "#2b4524", eye: "#9bff8a", trim: "#3f6233", camo: true },
  ember: { hi: "#ffb48a", mid: "#c2412b", lo: "#3a0f0a", eye: "#ffcf5a", trim: "#7a1f14" },
  aurum: { hi: "#fff6c8", mid: "#e0b23c", lo: "#7a5410", eye: "#ffffff", trim: "#a87a1a" },
};

export function DroidBot({ size = 54, mood = "idle", skin = "classic" }: { size?: number; mood?: "idle" | "happy" | "alert"; skin?: string }) {
  const id = useId().replace(/:/g, "");
  const s = DROID_SKINS[skin] ?? DROID_SKINS.classic;
  const eye = mood === "alert" ? "#ff8a4d" : s.eye ?? "var(--blade)";
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" aria-hidden="true" className="droid__bot">
      <defs>
        <radialGradient id={`body${id}`} cx="0.35" cy="0.3" r="0.8">
          <stop offset="0" stopColor={s.hi} />
          <stop offset="0.55" stopColor={s.mid} />
          <stop offset="1" stopColor={s.lo} />
        </radialGradient>
        <radialGradient id={`eye${id}`} cx="0.4" cy="0.35" r="0.7">
          <stop offset="0" stopColor="#ffffff" />
          <stop offset="0.35" stopColor={eye} />
          <stop offset="1" stopColor="#05101a" />
        </radialGradient>
      </defs>
      <ellipse cx="32" cy="60" rx="14" ry="2.5" fill="rgba(var(--blade-rgb), .25)" />
      <path d="M9 30 3 26v12l6-3Z M55 30l6-4v12l-6-3Z" fill={s.trim} />
      <line x1="32" y1="9" x2="32" y2="3" stroke="#9aa4c4" strokeWidth="2" />
      <circle cx="32" cy="3" r="2.2" fill={eye} />
      <circle cx="32" cy="32" r="22" fill={`url(#body${id})`} />
      {s.camo && (
        <g fill={s.lo} opacity="0.55">
          <ellipse cx="20" cy="40" rx="5" ry="3" /><ellipse cx="44" cy="44" rx="6" ry="3.5" /><ellipse cx="42" cy="18" rx="4" ry="2.5" />
        </g>
      )}
      <path d="M12 36c6 4 34 4 40 0" stroke="#4b536f" strokeWidth="2" fill="none" />
      <circle cx="32" cy="29" r="10" fill="#12172a" />
      <circle cx="32" cy="29" r="7.5" fill={`url(#eye${id})`} />
      <circle cx="29.5" cy="26.5" r="2" fill="#fff" opacity="0.85" />
      {mood === "happy" && <path d="M26 44q6 4 12 0" stroke="var(--blade)" strokeWidth="2" fill="none" strokeLinecap="round" />}
      <text x="32" y="51.5" textAnchor="middle" fontSize="5" fontFamily="Oxanium" fontWeight="700" fill="#2b3149">BX-42</text>
    </svg>
  );
}

const PLANET_DETAIL: Record<string, (c: string) => ReactNode> = {
  dunerra: () => (
    <>
      <path d="M8 58c12-6 24-6 36 0s24 6 36 0" stroke="rgba(120,60,10,.35)" strokeWidth="5" fill="none" />
      <path d="M10 40c12-5 24-5 36 0s22 5 34 0" stroke="rgba(255,240,200,.25)" strokeWidth="4" fill="none" />
    </>
  ),
  glacivar: () => (
    <>
      <ellipse cx="45" cy="14" rx="22" ry="7" fill="rgba(255,255,255,.75)" />
      <ellipse cx="45" cy="77" rx="20" ry="6" fill="rgba(255,255,255,.6)" />
      <path d="M20 45l10-4 8 6 12-5" stroke="rgba(255,255,255,.4)" strokeWidth="2" fill="none" />
    </>
  ),
  verdalis: () => (
    <>
      <circle cx="30" cy="35" r="10" fill="rgba(20,90,40,.55)" />
      <circle cx="58" cy="52" r="13" fill="rgba(20,90,40,.5)" />
      <circle cx="40" cy="64" r="7" fill="rgba(20,90,40,.45)" />
      <circle cx="62" cy="28" r="5" fill="rgba(120,200,255,.5)" />
    </>
  ),
  pyrrhos: () => (
    <>
      <path d="M18 30l14 10-4 12 16 6M52 20l-4 16 14 8M30 70l12-10 16 4" stroke="#ffe08a" strokeWidth="2.2" fill="none" strokeLinecap="round" />
      <circle cx="45" cy="45" r="36" fill="rgba(60,0,0,.15)" />
    </>
  ),
  nimbara: () => (
    <>
      <path d="M10 35h70M8 47h74M12 59h66" stroke="rgba(255,255,255,.35)" strokeWidth="5" strokeLinecap="round" />
      <rect x="40" y="38" width="10" height="14" rx="2" fill="rgba(255,255,255,.6)" />
    </>
  ),
  forge: () => (
    <>
      <circle cx="30" cy="30" r="8" fill="rgba(20,10,5,.45)" />
      <circle cx="60" cy="58" r="11" fill="rgba(20,10,5,.4)" />
      <circle cx="34" cy="66" r="5" fill="rgba(20,10,5,.4)" />
      <path d="M14 48l14-6 10 8 14-10 12 4 14-6M40 22l6 10-4 8" stroke="#ffd27a" strokeWidth="2.2" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      <circle cx="45" cy="45" r="36" fill="rgba(80,20,0,.12)" />
    </>
  ),
  aurelia: () => (
    <>
      {Array.from({ length: 26 }, (_, i) => (
        <circle key={i} cx={20 + ((i * 37) % 52)} cy={22 + ((i * 23) % 48)} r={1.3} fill="#fff6c2" opacity={0.9} />
      ))}
      <ellipse cx="45" cy="45" rx="44" ry="10" fill="none" stroke="rgba(255,230,140,.6)" strokeWidth="2.5" transform="rotate(-18 45 45)" />
    </>
  ),
};

export function Planet({ code, color, size = 64, dim = false, glow = false }: { code: string; color: string; size?: number; dim?: boolean; glow?: boolean }) {
  const id = useId().replace(/:/g, "");
  return (
    <svg width={size} height={size} viewBox="0 0 90 90" aria-hidden="true" style={{ opacity: dim ? 0.38 : 1, filter: glow ? `drop-shadow(0 0 10px ${color})` : undefined }}>
      <defs>
        <radialGradient id={`pl${id}`} cx="0.32" cy="0.3" r="0.85">
          <stop offset="0" stopColor="#ffffff" stopOpacity="0.9" />
          <stop offset="0.25" stopColor={color} />
          <stop offset="1" stopColor="#05060f" />
        </radialGradient>
        <clipPath id={`clip${id}`}><circle cx="45" cy="45" r="36" /></clipPath>
      </defs>
      <circle cx="45" cy="45" r="36" fill={`url(#pl${id})`} />
      <g clipPath={`url(#clip${id})`}>{PLANET_DETAIL[code]?.(color)}</g>
      <circle cx="45" cy="45" r="36" fill="none" stroke="rgba(255,255,255,.18)" />
    </svg>
  );
}

const TIER: Record<Achievement["tier"], [string, string]> = {
  bronze: ["#ffcf9e", "#9c5a2a"],
  silver: ["#ffffff", "#7d8aa8"],
  gold: ["#fff3b0", "#c08a12"],
  legendary: ["#f3e1ff", "#6b3fd6"],
};

const GLYPH_PATH: Record<string, string> = {
  moon: "M19 14.5A7.5 7.5 0 1 1 9.5 5a6 6 0 0 0 9.5 9.5Z",
  return: "M9 14 4.5 9.5 9 5M4.5 9.5h10a5 5 0 0 1 0 10H11",
  wall: "M4 6h16v12H4zM4 10h16M4 14h16M9 6v4M15 6v4M12 10v4M9 14v4M15 14v4",
  crown: "M4 18h16l1-10-5 3.5L12 5l-4 6.5L3 8l1 10Z",
  chain: "M10 14a3.5 3.5 0 0 1 0-5l2-2a3.5 3.5 0 0 1 5 5l-1 1M14 10a3.5 3.5 0 0 1 0 5l-2 2a3.5 3.5 0 0 1-5-5l1-1",
  skull: "M12 4c-4 0-7 2.8-7 6.5 0 2.2 1 3.7 2.3 4.6V18h9.4v-2.9c1.3-.9 2.3-2.4 2.3-4.6C19 6.8 16 4 12 4ZM9.3 11h.01M14.7 11h.01M10.5 18v-2M13.5 18v-2",
  wrench: "M14.5 5a4.5 4.5 0 0 0 4.5 6l-7.5 7.5a2 2 0 0 1-3-3L16 8",
  ledger: "M5 4h11a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3ZM5 17a3 3 0 0 1 3-3h11M9 8h6",
  feather: "M20 4c-7 0-13 5-13 12v4M7 20l9-9M11 15h5M14 11h4",
  fuel: "M7 3v8a2 2 0 0 0 2 2v8M5 3v5M9 3v5M16 3c-2 2-2 6 0 8v10",
  lotus: "M12 20c-4 0-7-3-8-6 3 0 6 1 8 4 2-3 5-4 8-4-1 3-4 6-8 6ZM12 18c-2-3-2-7 0-11 2 4 2 8 0 11Z",
  orbit: "M12 12m-2 0a2 2 0 1 0 4 0a2 2 0 1 0-4 0M3.5 12a8.5 3.8 0 1 0 17 0a8.5 3.8 0 1 0-17 0",
  planet: "M12 12m-5 0a5 5 0 1 0 10 0a5 5 0 1 0-10 0M3 15.5c2 1.5 16-5.5 18-7.5",
  anvil: "M3.5 7.5h13.5c0 2.7-2 4.5-4.7 4.5H12v3h3v3.5H7V15h3v-3H8.2C5.5 12 3.5 10.2 3.5 7.5ZM17 7.5h3.5",
  gauge: "M4 16a8 8 0 0 1 16 0M12 16l4.5-5M7 16h.01M17 16h.01",
  steps: "M8 3.5c1.6 0 2.5 1.9 2.5 4.3S9.4 12.5 8 12.5 5.5 10.2 5.5 7.8 6.4 3.5 8 3.5ZM16 7.5c1.6 0 2.5 1.9 2.5 4.3s-1.1 4.7-2.5 4.7-2.5-2.3-2.5-4.7.9-4.3 2.5-4.3Z",
};
const GLYPH_ICON: Record<string, string> = {
  boot: "k_runwalk", map: "route", sunrise: "sun", warp: "k_strides", shield: "shield", star: "star",
  galaxy: "galaxy", bolt: "bolt",
};
const GLYPH_TEXT: Record<string, string> = { "5k": "5K", "10k": "10K", half: "½" };

export function Emblem({ a, size = 64, locked = false }: { a: Pick<Achievement, "tier" | "glyph" | "name">; size?: number; locked?: boolean }) {
  const id = useId().replace(/:/g, "");
  const [hi, lo] = locked ? ["#3b4360", "#1a1f33"] : TIER[a.tier];
  const glyphColor = locked ? "#59627f" : "#1a1405";
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" role="img" aria-label={locked ? `${a.name} (locked)` : a.name}>
      <defs>
        <linearGradient id={`em${id}`} x1="0" y1="0" x2="0.4" y2="1">
          <stop offset="0" stopColor={hi} />
          <stop offset="1" stopColor={lo} />
        </linearGradient>
      </defs>
      <path d="M32 3 56 16v32L32 61 8 48V16Z" fill={`url(#em${id})`} stroke={locked ? "#2b3150" : "rgba(255,255,255,.55)"} strokeWidth="1.5" />
      <path d="M32 9 51 19.5v25L32 55 13 44.5v-25Z" fill="none" stroke={locked ? "#2b3150" : "rgba(0,0,0,.25)"} strokeWidth="1.2" />
      {locked ? (
        <text x="32" y="39" textAnchor="middle" fontSize="18" fontFamily="Oxanium" fontWeight="700" fill={glyphColor}>?</text>
      ) : GLYPH_TEXT[a.glyph] ? (
        <text x="32" y="38" textAnchor="middle" fontSize={a.glyph === "half" ? 20 : 14} fontFamily="Oxanium" fontWeight="800" fill={glyphColor}>
          {GLYPH_TEXT[a.glyph]}
        </text>
      ) : GLYPH_PATH[a.glyph] ? (
        <g transform="translate(18 18) scale(1.17)" stroke={glyphColor} strokeWidth="2" fill="none" strokeLinecap="round" strokeLinejoin="round">
          <path d={GLYPH_PATH[a.glyph]} />
        </g>
      ) : (
        <g transform="translate(18 18)" color={glyphColor}>
          <Icon name={GLYPH_ICON[a.glyph] ?? "star"} size={28} strokeWidth={2.2} />
        </g>
      )}
    </svg>
  );
}
