/** The Forge (bodyweight program), fitness trials and daily steps. */
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api } from "./api";
import { keys, useInvalidateGame } from "./queries";
import type {
  ForgeLevel, ForgeSettings, ForgeState, LadderRung, Pattern, PushupVariant, Reward, RoutineInfo, RoutineStep, StepsState, StepVariant,
  TrainingFocus, TrialResult,
} from "./types";

export const forgeKey = ["forge"] as const;
export const stepsKey = ["steps"] as const;

export const useForge = () => useQuery({ queryKey: forgeKey, queryFn: () => api<ForgeState>("/forge") });

export const useForgeRoutine = (code: string, workoutId: string | null) =>
  useQuery({
    queryKey: ["forge-routine", code, workoutId],
    queryFn: () => api<{ routine: RoutineInfo; steps: RoutineStep[] }>(
      `/forge/routines/${encodeURIComponent(code)}${workoutId ? `?workout_id=${encodeURIComponent(workoutId)}` : ""}`),
    staleTime: 0,
  });

function useRefreshForge() {
  const qc = useQueryClient();
  const invalidate = useInvalidateGame();
  return (state?: ForgeState) => {
    if (state) qc.setQueryData(forgeKey, state);
    else qc.invalidateQueries({ queryKey: forgeKey });
    qc.invalidateQueries({ queryKey: keys.me });
    qc.invalidateQueries({ queryKey: ["training-sessions"] });
    qc.invalidateQueries({ queryKey: ["body"] });
    return invalidate();
  };
}

export function useForgeSettings() {
  const refresh = useRefreshForge();
  return useMutation({
    mutationFn: (patch: Partial<ForgeSettings> & { focus?: TrainingFocus }) =>
      api<ForgeState>("/forge/settings", { method: "PUT", body: patch }),
    onSuccess: (s) => refresh(s),
  });
}

/** Easier/harder swaps stick for the next session. */
export function useSetLevel() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (body: { pattern: string; level: number }) =>
      api<{ levels: ForgeLevel[] }>("/forge/levels", { method: "PATCH", body }),
    onSuccess: (r) => {
      qc.setQueryData<ForgeState>(forgeKey, (s) => (s ? { ...s, levels: r.levels } : s));
      qc.invalidateQueries({ queryKey: forgeKey });
    },
  });
}

export function useLogTrial() {
  const refresh = useRefreshForge();
  return useMutation({
    mutationFn: (body: Record<string, unknown>) => api<TrialResult>("/forge/trials", { method: "POST", body }),
    onSuccess: () => refresh(),
  });
}

export function useDeleteTrial() {
  const refresh = useRefreshForge();
  return useMutation({
    mutationFn: (id: string) => api<{ ok: boolean }>(`/forge/trials/${id}`, { method: "DELETE" }),
    onSuccess: () => refresh(),
  });
}

export const useSteps = () => useQuery({ queryKey: stepsKey, queryFn: () => api<StepsState>("/steps") });

function useRefreshSteps() {
  const qc = useQueryClient();
  return (s: StepsState) => {
    qc.setQueryData(stepsKey, s);
    qc.invalidateQueries({ queryKey: keys.dashboard });
    qc.invalidateQueries({ queryKey: keys.game });
  };
}

export function useLogSteps() {
  const refresh = useRefreshSteps();
  return useMutation({
    mutationFn: ({ date, steps }: { date: string; steps: number }) =>
      api<StepsState & { reward: Reward | null }>(`/steps/${date}`, { method: "PUT", body: { steps } }),
    onSuccess: (s) => refresh(s),
  });
}

export function useStepsSettings() {
  const refresh = useRefreshSteps();
  return useMutation({
    mutationFn: (body: { goal?: number; auto?: boolean }) => api<StepsState>("/steps/settings", { method: "PATCH", body }),
    onSuccess: (s) => refresh(s),
  });
}

/* ------------------------------------------------------------------ helpers */

export const PATTERN_GLYPH: Record<string, string> = {
  squat: "k_strength", lunge: "k_runwalk", hinge: "bolt", push: "launch", pull: "move", core: "shield", side: "route", calf: "k_strides",
};

export const isForgeMission = (m: { kind: string; structure: { type?: string } | null }) =>
  m.kind === "trial" || (m.kind === "strength" && m.structure?.type === "forge");

export function forgeSessionLink(m: { id: string; structure: { routine?: string } | null }): string {
  return `/forge/session/${m.structure?.routine ?? "forge_full_a"}?workout=${m.id}`;
}

export const steps = (n: number | null | undefined) => (n == null ? "—" : n.toLocaleString());

export const DAYS_LABEL: Record<number, string> = { 2: "2 days", 3: "3 days", 4: "4 days", 5: "5 days" };

function variantOf(rung: LadderRung | undefined): StepVariant | null {
  return rung ? { level: rung.level, exercise: rung.code, name: rung.name, cue: rung.cue, per_side: rung.per_side } : null;
}

/** Move every remaining step of one movement pattern a rung up or down the ladder. */
export function swapSteps(steps: RoutineStep[], from: number, pattern: Pattern, delta: number, ladder: LadderRung[]): RoutineStep[] {
  return steps.map((s, i) => {
    if (i < from || s.type !== "work" || s.pattern !== pattern || s.level == null) return s;
    const level = Math.min(6, Math.max(1, s.level + delta));
    const rung = ladder[level - 1];
    if (!rung || level === s.level) return s;
    return {
      ...s, exercise: rung.code, name: rung.name, level,
      cue: rung.per_side && !s.side ? `${rung.cue} Switch sides halfway.` : rung.cue,
      side: rung.per_side ? s.side : null,
      easier: variantOf(ladder[level - 2]), harder: variantOf(ladder[level]),
    };
  });
}

/** The push-up version to suggest for a trial, from the current push level. */
export function defaultVariant(pushLevel: number): PushupVariant {
  return pushLevel <= 1 ? "wall" : pushLevel === 2 ? "incline" : pushLevel === 3 ? "knee" : "full";
}
