import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import { NavLink, useNavigate } from "react-router";
import { Icon } from "./Icon";
import { useAuth } from "../auth/AuthContext";
import { KIND_LABEL, missionTarget, relativeDay, DAY_NAMES, weekdayIndex, parseDate } from "../lib/format";
import { KindIcon } from "./Icon";
import type { Mission, Units } from "../lib/types";

/* ------------------------------------------------------------------ toasts */

interface Toast { id: number; text: string; kind: "info" | "error" }
const ToastCtx = createContext<(text: string, kind?: Toast["kind"]) => void>(() => undefined);

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<Toast[]>([]);
  const push = useCallback((text: string, kind: Toast["kind"] = "info") => {
    const id = Date.now() + Math.random();
    setToasts((t) => [...t.slice(-2), { id, text, kind }]);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 4200);
  }, []);
  return (
    <ToastCtx.Provider value={push}>
      {children}
      <div className="toast-wrap" role="status" aria-live="polite">
        {toasts.map((t) => (
          <div key={t.id} className={`toast${t.kind === "error" ? " toast--error" : ""}`}>
            <Icon name={t.kind === "error" ? "warning" : "info"} size={18} />
            <span>{t.text}</span>
          </div>
        ))}
      </div>
    </ToastCtx.Provider>
  );
}

export const useToast = () => useContext(ToastCtx);

/* ------------------------------------------------------------------ modal */

export function Modal({ open, onClose, children, center = false, label }: {
  open: boolean; onClose?: () => void; children: ReactNode; center?: boolean; label: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    const prev = document.activeElement as HTMLElement | null;
    ref.current?.focus();
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && onClose?.();
    document.addEventListener("keydown", onKey);
    const overflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      document.removeEventListener("keydown", onKey);
      document.body.style.overflow = overflow;
      prev?.focus?.();
    };
  }, [open, onClose]);
  if (!open) return null;
  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div
        ref={ref} tabIndex={-1} role="dialog" aria-modal="true" aria-label={label}
        className={`modal${center ? " modal--center" : ""}`} onClick={(e) => e.stopPropagation()}
      >
        {children}
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------ layout */

export function TopBar({ title, back, right }: { title?: ReactNode; back?: string | true; right?: ReactNode }) {
  const nav = useNavigate();
  return (
    <header className="topbar">
      {back ? (
        <button className="topbar__back" onClick={() => (back === true ? nav(-1) : nav(back))}>
          <Icon name="chevronLeft" size={18} /> Back
        </button>
      ) : (
        <span />
      )}
      {title && <h1 className="topbar__title">{title}</h1>}
      {right ?? <span style={{ width: 42 }} />}
    </header>
  );
}

export function PageTitle({ kicker, title, children }: { kicker?: string; title: ReactNode; children?: ReactNode }) {
  return (
    <div className="stack stack--sm">
      {kicker && <span className="label">{kicker}</span>}
      <h1>{title}</h1>
      {children}
    </div>
  );
}

export function TabBar() {
  const { user } = useAuth();
  // Bodyweight first: the Forge takes the centre slot; runs still launch from their mission cards.
  const center = user?.profile.training_focus === "bodyweight"
    ? { to: "/forge", icon: "anvil", label: "Forge", launch: true }
    : { to: "/run", icon: "launch", label: "Launch", launch: true };
  const tabs: { to: string; icon: string; label: string; end?: boolean; launch?: boolean }[] = [
    { to: "/", icon: "base", label: "Base", end: true },
    { to: "/missions", icon: "missions", label: "Missions" },
    center,
    { to: "/logbook", icon: "log", label: "Logbook" },
    { to: "/galaxy", icon: "galaxy", label: "Galaxy" },
  ];
  return (
    <nav className="tabbar" aria-label="Main">
      <div className="tabbar__inner">
        {tabs.map((t) => (
          <NavLink key={t.to} to={t.to} end={t.end} className={({ isActive }) => `tab${t.launch ? " tab--launch" : ""}${isActive ? " active" : ""}`}>
            {t.launch ? <span className="launch-orb"><Icon name={t.icon} /></span> : <Icon name={t.icon} />}
            <span>{t.label}</span>
          </NavLink>
        ))}
      </div>
    </nav>
  );
}

export function Loading() {
  return (
    <div className="loading-screen" aria-busy="true" aria-label="Loading">
      <div className="spinner" />
    </div>
  );
}

export function ErrorPanel({ message, onRetry }: { message: string; onRetry?: () => void }) {
  return (
    <div className="holo empty">
      <Icon name="wifiOff" size={30} />
      <p>{message}</p>
      {onRetry && <button className="btn btn--ghost btn--sm" onClick={onRetry}>Retry</button>}
    </div>
  );
}

/* ------------------------------------------------------------------ missions */

const STATUS_LABEL: Record<string, string> = {
  completed: "Complete", partial: "Partial", attempted: "Attempted", done: "Done", skipped: "Skipped",
  missed: "Missed", today: "Today", upcoming: "",
};

export function StatusChip({ status }: { status: string }) {
  const cls = status === "completed" || status === "done" ? "chip--ok" : status === "partial" ? "chip--warn"
    : status === "missed" ? "chip--danger" : status === "today" ? "chip--blade" : "";
  if (!STATUS_LABEL[status]) return null;
  return <span className={`chip ${cls}`}>{STATUS_LABEL[status]}</span>;
}

export function MissionRow({ m, units, today, showDay = true }: { m: Mission; units: Units; today: string; showDay?: boolean }) {
  const nav = useNavigate();
  const d = parseDate(m.date);
  const cls = ["mission-row", m.status === "today" && "is-today", ["completed", "done", "partial"].includes(m.status) && "is-done",
    m.status === "missed" && "is-missed", m.status === "skipped" && "is-skipped"].filter(Boolean).join(" ");
  return (
    <button className={cls} onClick={() => nav(`/missions/${m.id}`)}>
      {showDay && (
        <div className="mission-row__day">
          <span>{DAY_NAMES[weekdayIndex(m.date)]}</span>
          <b>{d.getDate()}</b>
        </div>
      )}
      <div className="mission-row__icon" style={{ color: m.kind === "long" ? "var(--gold)" : "var(--blade)" }}>
        <KindIcon kind={m.kind} />
      </div>
      <div className="grow">
        <div style={{ fontWeight: 600, lineHeight: 1.25 }}>{m.title}</div>
        <div className="small dim">
          {KIND_LABEL[m.kind]}
          {missionTarget(m, units) && ` · ${missionTarget(m, units)}`}
          {!showDay && ` · ${relativeDay(m.date, today)}`}
        </div>
      </div>
      <StatusChip status={m.status} />
    </button>
  );
}

export function Field({ label, hint, error, children }: { label: string; hint?: ReactNode; error?: string; children: ReactNode }) {
  return (
    <label className="field">
      <span>{label}</span>
      {children}
      {error ? <span className="field-error">{error}</span> : hint ? <span className="field-hint">{hint}</span> : null}
    </label>
  );
}

export function Segmented<T extends string | number>({ value, options, onChange, label }: {
  value: T; options: { value: T; label: string }[]; onChange: (v: T) => void; label: string;
}) {
  return (
    <div className="segmented" role="group" aria-label={label}>
      {options.map((o) => (
        <button key={String(o.value)} type="button" aria-pressed={o.value === value} onClick={() => onChange(o.value)}>
          {o.label}
        </button>
      ))}
    </div>
  );
}
