/** Weekly mission report and heat-aware run timing. */
import { keepPreviousData, useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api } from "./api";
import { keys } from "./queries";
import type { HeatLevel, User, Weather, WeatherLocation, WeatherPlace, WeeklyReport } from "./types";

export const reportKey = (start: string | null) => ["report", start ?? "latest"] as const;
export const weatherKey = ["weather"] as const;

export function useReport(start: string | null) {
  return useQuery({
    queryKey: reportKey(start),
    queryFn: () =>
      api<{ report: WeeklyReport | null; first_report_on?: string }>(`/report/week${start ? `?start=${start}` : ""}`),
    placeholderData: keepPreviousData,
  });
}

export function useMarkReportSeen() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (start: string) => api<{ seen: string }>("/report/seen", { method: "POST", body: { start } }),
    onSuccess: () => qc.invalidateQueries({ queryKey: keys.dashboard }),
  });
}

export function useWeather(enabled: boolean) {
  return useQuery({
    queryKey: weatherKey,
    queryFn: () => api<Weather>("/weather"),
    enabled,
    staleTime: 15 * 60 * 1000,
    retry: 1,
  });
}

export async function searchPlaces(q: string, signal?: AbortSignal): Promise<WeatherPlace[]> {
  const r = await api<{ places: WeatherPlace[] }>(`/weather/places?q=${encodeURIComponent(q)}`, { signal });
  return r.places;
}

export function useSetWeatherLocation() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (loc: WeatherLocation | null) =>
      api<{ location: WeatherLocation | null }>("/weather/location", loc ? { method: "PUT", body: loc } : { method: "DELETE" }),
    onSuccess: (r) => {
      qc.setQueryData<User | null>(keys.me, (u) =>
        u ? { ...u, profile: { ...u.profile, weather_city: r.location?.name ?? null } } : u);
      void qc.invalidateQueries({ queryKey: weatherKey });
      void qc.invalidateQueries({ queryKey: keys.dashboard });
    },
  });
}

export const HEAT_LABEL: Record<HeatLevel, string> = {
  ok: "Comfortable",
  warm: "Warm",
  hot: "Hot",
  danger: "Dangerous heat",
};

/** "today" / "tomorrow" / weekday for an advice date. */
export function adviceDay(date: string, today: string): string {
  if (date === today) return "today";
  const t = new Date(`${today}T12:00:00`);
  t.setDate(t.getDate() + 1);
  if (date === t.toISOString().slice(0, 10)) return "tomorrow";
  return new Date(`${date}T12:00:00`).toLocaleDateString(undefined, { weekday: "long" });
}

/** "7–13 Dec" style label for a report week. */
export function weekRange(start: string, end: string): string {
  const s = new Date(`${start}T12:00:00`);
  const e = new Date(`${end}T12:00:00`);
  const mon = (d: Date) => d.toLocaleDateString(undefined, { month: "short" });
  return s.getMonth() === e.getMonth()
    ? `${s.getDate()}–${e.getDate()} ${mon(e)}`
    : `${s.getDate()} ${mon(s)} – ${e.getDate()} ${mon(e)}`;
}
