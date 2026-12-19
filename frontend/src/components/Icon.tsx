import type { MissionKind } from "../lib/types";

const PATHS: Record<string, string> = {
  base: "M3 11.5 12 4l9 7.5M5.5 9.5V20h13V9.5M9.5 20v-6h5v6",
  missions: "M8 6h12M8 12h12M8 18h12M3.5 6h.01M3.5 12h.01M3.5 18h.01",
  launch: "M12 2.5c3.5 2.2 5.5 6 5.5 10.5L15 16H9l-2.5-3C6.5 8.5 8.5 4.7 12 2.5ZM12 9.5a1.5 1.5 0 1 0 0-.01M9 16l-1.5 4.5L12 19l4.5 1.5L15 16",
  log: "M6 3.5h10.5a1.5 1.5 0 0 1 1.5 1.5v15l-3-2-3 2-3-2-3 2V5A1.5 1.5 0 0 1 6 3.5ZM9 8h6M9 12h6",
  galaxy: "M12 12m-2 0a2 2 0 1 0 4 0a2 2 0 1 0-4 0M12 3c5 0 9 2.5 9 6s-6 4-9 3-9 0-9 3 4 6 9 6M3 9c0-3.5 4-6 9-6",
  gear: "M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6ZM19.4 13.5l1.6 1-1.8 3.1-1.8-.6a7 7 0 0 1-2 1.2l-.4 1.8h-3.6l-.4-1.8a7 7 0 0 1-2-1.2l-1.8.6L3 14.5l1.6-1a7 7 0 0 1 0-3L3 9.5l1.8-3.1 1.8.6a7 7 0 0 1 2-1.2L9 4h3.6l.4 1.8a7 7 0 0 1 2 1.2l1.8-.6L21 9.5l-1.6 1a7 7 0 0 1 0 3Z",
  user: "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8ZM4.5 20.5c1-3.8 4-5.5 7.5-5.5s6.5 1.7 7.5 5.5",
  play: "M8 5.5v13l10.5-6.5L8 5.5Z",
  pause: "M8 5v14M16 5v14",
  stop: "M6.5 6.5h11v11h-11z",
  check: "M5 12.5l4.5 4.5L19 7.5",
  x: "M6 6l12 12M18 6 6 18",
  chevronRight: "M9 5l7 7-7 7",
  chevronLeft: "M15 5l-7 7 7 7",
  chevronDown: "M5 9l7 7 7-7",
  plus: "M12 5v14M5 12h14",
  upload: "M12 16V4M7 9l5-5 5 5M4.5 15v4.5h15V15",
  download: "M12 4v12M7 11l5 5 5-5M4.5 15v4.5h15V15",
  calendar: "M4.5 6.5h15v13h-15zM4.5 10.5h15M8.5 4v4M15.5 4v4",
  shield: "M12 3l7.5 3v5.5c0 4.5-3.2 8.2-7.5 9.5-4.3-1.3-7.5-5-7.5-9.5V6L12 3Z",
  key: "M14.5 9.5a4 4 0 1 1-1.2-2.8M14.5 9.5H21v3M18 9.5v3",
  faceid: "M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16M9 9.5v1M15 9.5v1M12 9.5v3.5h-1M9.5 15.5c1.4 1.2 3.6 1.2 5 0",
  flame: "M12 21c-3.9 0-6.5-2.6-6.5-6.2 0-3.2 2.2-5.3 3.7-7.2.3 1.6 1.2 2.7 2.3 3.2-.2-3 1.2-5.8 3.6-7.8.2 3 1.7 4.7 2.9 6.4 1 1.4 1.5 3 1.5 5.1C19.5 18.3 16.1 21 12 21Z",
  thermo: "M10 14.5V5a2 2 0 1 1 4 0v9.5a4 4 0 1 1-4 0ZM12 17.5v-6",
  trophy: "M8 4h8v5a4 4 0 0 1-8 0V4ZM8 6H4.5c0 3 1.5 4.5 3.7 4.8M16 6h3.5c0 3-1.5 4.5-3.7 4.8M12 13v4M8.5 20.5h7M9.5 17h5v3.5h-5z",
  clock: "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18ZM12 7v5l3.5 2",
  route: "M6 19a2 2 0 1 0 0-4 2 2 0 0 0 0 4ZM18 9a2 2 0 1 0 0-4 2 2 0 0 0 0 4ZM6 15V9.5A3.5 3.5 0 0 1 9.5 6H12M18 9v5.5a3.5 3.5 0 0 1-3.5 3.5H12",
  trash: "M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13M10 11v5.5M14 11v5.5",
  logout: "M14.5 4.5h4v15h-4M10 16l-4-4 4-4M6 12h10",
  info: "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18ZM12 11v6M12 7.5h.01",
  warning: "M12 4 2.5 20h19L12 4ZM12 10v4.5M12 17.5h.01",
  star: "M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 17l-5.2 2.7 1-5.9-4.3-4.1 5.9-.8L12 3.5Z",
  bolt: "M13 2.5 5 13.5h6l-1 8 8-11h-6l1-8Z",
  heart: "M12 20s-7.5-4.6-7.5-10A4.2 4.2 0 0 1 12 7.4 4.2 4.2 0 0 1 19.5 10c0 5.4-7.5 10-7.5 10Z",
  edit: "M4.5 19.5h4l10-10-4-4-10 10v4ZM13 7l4 4",
  skip: "M6 6v12l8.5-6L6 6ZM17.5 6v12",
  move: "M12 3v18M8 7l4-4 4 4M8 17l4 4 4-4",
  copy: "M8.5 8.5h11v11h-11zM5 15.5H4.5v-11h11V5",
  lock: "M6.5 10.5h11v9h-11zM8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5",
  wifiOff: "M3 3l18 18M8.5 16.5a5 5 0 0 1 7 0M5 13a10 10 0 0 1 4-2.4M12 20h.01M19 13a10 10 0 0 0-2.3-1.6M2 9.5a15 15 0 0 1 5-2.9M22 9.5a15 15 0 0 0-11-4",
  gps: "M12 12m-3 0a3 3 0 1 0 6 0a3 3 0 1 0-6 0M12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M12 19a7 7 0 1 0 0-14 7 7 0 0 0 0 14Z",
  volume: "M4.5 9.5h3l4.5-4v13l-4.5-4h-3v-5ZM16 9a4 4 0 0 1 0 6M18.5 6.5a7.5 7.5 0 0 1 0 11",
  mute: "M4.5 9.5h3l4.5-4v13l-4.5-4h-3v-5ZM16.5 9.5l5 5M21.5 9.5l-5 5",
  sun: "M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8ZM12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4",
  share: "M12 3.5v11M8 7.5l4-4 4 4M6 11H4.5v9.5h15V11H18",
  music: "M9 18V5.5l11-2V16M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0ZM20 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0Z",
  prev: "M18 6v12L9.5 12 18 6ZM6.5 6v12",
  // mission kinds
  k_runwalk: "M13.5 4.5a1.5 1.5 0 1 0 0-.01M9 21l2.5-6.5 3 2.5V21M7.5 11.5l3-3.5 3.5 1 2 3h2.5M10.5 8l-1 5",
  k_easy: "M12 12m-8 0a8 8 0 1 0 16 0a8 8 0 1 0-16 0M7.5 12h9M14 9l3 3-3 3",
  k_strides: "M3.5 8h7M5.5 12h9M3.5 16h7M14 6.5l6 5.5-6 5.5",
  k_long: "M4 18c2.5-7 5-10 8-10s5.5 3 8 10M6.5 13l-2-2.5M17.5 13l2-2.5M9.5 9.5 8.5 6M14.5 9.5l1-3.5",
  k_tempo: "M13 2.5 5 13.5h6l-1 8 8-11h-6l1-8Z",
  k_intervals: "M3 17h3V9h4v8h4V5h4v12h3",
  k_fartlek: "M3 15c2 0 2-6 4.5-6S10 15 12 15s2.5-9 5-9 2.5 9 4 9",
  k_hills: "M2.5 19l6-10 4 6 3-4 6 8h-19Z",
  k_shakeout: "M12 4v4M12 16v4M4 12h4M16 12h4M12 12m-3 0a3 3 0 1 0 6 0a3 3 0 1 0-6 0",
  k_race: "M5 21V4M5 4.5h12l-2.5 4 2.5 4H5",
  k_strength: "M4 9.5v5M7 7.5v9M17 7.5v9M20 9.5v5M7 12h10",
  k_trial: "M4 16a8 8 0 0 1 16 0M12 16l4.5-5M7 16h.01M17 16h.01M12 8v.01",
  anvil: "M3.5 7.5h13.5c0 2.7-2 4.5-4.7 4.5H12v3h3v3.5H7V15h3v-3H8.2C5.5 12 3.5 10.2 3.5 7.5ZM17 7.5h3.5",
  steps: "M8 3.5c1.6 0 2.5 1.9 2.5 4.3S9.4 12.5 8 12.5 5.5 10.2 5.5 7.8 6.4 3.5 8 3.5ZM6 14.5h4V16a2 2 0 0 1-4 0ZM16 7.5c1.6 0 2.5 1.9 2.5 4.3s-1.1 4.7-2.5 4.7-2.5-2.3-2.5-4.7.9-4.3 2.5-4.3ZM14 18.5h4V20a2 2 0 0 1-4 0Z",
  minus: "M5 12h14",
};

export type IconName = keyof typeof PATHS;

export function Icon({ name, size = 22, className, strokeWidth = 1.8, title }: {
  name: IconName | string; size?: number; className?: string; strokeWidth?: number; title?: string;
}) {
  const d = PATHS[name] ?? PATHS.info;
  return (
    <svg
      width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={strokeWidth}
      strokeLinecap="round" strokeLinejoin="round" className={className} aria-hidden={title ? undefined : true}
      role={title ? "img" : undefined}
    >
      {title && <title>{title}</title>}
      <path d={d} />
    </svg>
  );
}

export function KindIcon({ kind, size = 20 }: { kind: MissionKind; size?: number }) {
  return <Icon name={`k_${kind}`} size={size} />;
}
