/** Weight-loss journey: weigh-ins, goal, fuel plan and guided sessions. */
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api } from "./api";
import { keys, useInvalidateGame } from "./queries";
import type { BodySettings, BodyState, Reward, RoutineInfo, RoutineStep, TrainingSessionInfo } from "./types";

export const bodyKey = ["body"] as const;
export const sessionsKey = ["training-sessions"] as const;

export const useBody = () => useQuery({ queryKey: bodyKey, queryFn: () => api<BodyState>("/body") });

function useRefresh() {
  const qc = useQueryClient();
  const invalidate = useInvalidateGame();
  return (state?: BodyState) => {
    if (state) qc.setQueryData(bodyKey, state);
    qc.invalidateQueries({ queryKey: keys.me });
    return invalidate();
  };
}

export function useSaveBodySettings() {
  const refresh = useRefresh();
  return useMutation({
    mutationFn: (patch: Partial<BodySettings>) => api<BodyState>("/body/settings", { method: "PUT", body: patch }),
    onSuccess: (s) => refresh(s),
  });
}

export function useAddWeighIn() {
  const refresh = useRefresh();
  return useMutation({
    mutationFn: (body: { weight_kg: number; date?: string; waist_cm?: number | null }) =>
      api<{ body: BodyState; reward: Reward }>("/body/entries", { method: "POST", body }),
    onSuccess: (r) => refresh(r.body),
  });
}

export function useDeleteWeighIn() {
  const refresh = useRefresh();
  return useMutation({
    mutationFn: (id: string) => api<BodyState>(`/body/entries/${id}`, { method: "DELETE" }),
    onSuccess: (s) => refresh(s),
  });
}

export const useRoutines = () =>
  useQuery({ queryKey: ["routines"], queryFn: () => api<{ level: number; routines: RoutineInfo[] }>("/sessions/routines") });

export const useRoutine = (code: string, level: number | null) =>
  useQuery({
    queryKey: ["routine", code, level],
    queryFn: () => api<{ routine: RoutineInfo; steps: RoutineStep[] }>(`/sessions/routines/${encodeURIComponent(code)}${level ? `?level=${level}` : ""}`),
  });

export const useTrainingSessions = () =>
  useQuery({
    queryKey: sessionsKey,
    queryFn: () => api<{ sessions: TrainingSessionInfo[]; counts: { strength: number; mobility: number }; level: number }>("/sessions"),
  });

export function useLogSession() {
  const qc = useQueryClient();
  const invalidate = useInvalidateGame();
  return useMutation({
    mutationFn: (body: Record<string, unknown>) =>
      api<{ session: TrainingSessionInfo; reward: Reward | null; duplicate: boolean }>("/sessions", { method: "POST", body }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: sessionsKey });
      qc.invalidateQueries({ queryKey: ["routines"] });
      qc.invalidateQueries({ queryKey: bodyKey });
      return invalidate();
    },
  });
}

/* ------------------------------------------------------------------ formatting */

export const kg = (v: number | null | undefined, digits = 1) => (v == null ? "—" : v.toFixed(digits));

/** "−0.4 kg/week", "+0.2 kg/week" or "steady". */
export function rateLabel(rate: number | null | undefined): string {
  if (rate == null) return "Not enough weigh-ins yet";
  if (Math.abs(rate) < 0.05) return "Holding steady";
  return `${rate < 0 ? "−" : "+"}${Math.abs(rate).toFixed(2)} kg / week`;
}

export function trendWord(rate: number | null | undefined): string {
  if (rate == null) return "—";
  if (rate <= -0.05) return "Descending";
  if (rate >= 0.05) return "Climbing";
  return "Steady";
}

export const PACES = [0.25, 0.4, 0.5, 0.75];
