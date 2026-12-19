import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { api } from "./api";
import type {
  Dashboard, GameState, Hangar, Mission, PasskeyInfo, Plan, PlanInput, PlanSummary, Profile, Recovery, Reward, RunDetail,
  RunSaveResponse, RunSummary, SessionInfo, Stats, User,
} from "./types";

export const keys = {
  me: ["me"] as const,
  dashboard: ["dashboard"] as const,
  plan: ["plan"] as const,
  game: ["game"] as const,
  stats: ["stats"] as const,
  runs: ["runs"] as const,
  run: (id: string) => ["run", id] as const,
  mission: (id: string) => ["mission", id] as const,
  sessions: ["sessions"] as const,
  passkeys: ["passkeys"] as const,
  securityLog: ["security-log"] as const,
  hangar: ["hangar"] as const,
  checkins: ["checkins"] as const,
};

/** Everything that depends on runs/missions. */
export function useInvalidateGame() {
  const qc = useQueryClient();
  return () =>
    Promise.all(
      [keys.dashboard, keys.plan, keys.game, keys.stats, keys.runs, keys.hangar, keys.checkins, ["forge"]].map((k) =>
        qc.invalidateQueries({ queryKey: k })),
    ).then(() => qc.invalidateQueries({ queryKey: ["mission"] }));
}

export const useDashboard = () => useQuery({ queryKey: keys.dashboard, queryFn: () => api<Dashboard>("/dashboard") });
export const useGame = () => useQuery({ queryKey: keys.game, queryFn: () => api<GameState>("/game") });
export const useStats = () => useQuery({ queryKey: keys.stats, queryFn: () => api<Stats>("/stats") });
export const usePlan = (enabled = true) =>
  useQuery({
    queryKey: keys.plan, queryFn: () => api<Plan>("/plan"), enabled,
    retry: (n, e) => (e as { status?: number }).status !== 404 && n < 2,
  });
export const useMission = (id: string) =>
  useQuery({ queryKey: keys.mission(id), queryFn: () => api<Mission>(`/workouts/${id}`), enabled: Boolean(id) });
export const useRuns = () =>
  useQuery({ queryKey: keys.runs, queryFn: () => api<{ runs: RunSummary[]; has_more: boolean }>("/runs?limit=100") });
export const useRun = (id: string) => useQuery({ queryKey: keys.run(id), queryFn: () => api<RunDetail>(`/runs/${id}`) });
export const useSessions = () =>
  useQuery({ queryKey: keys.sessions, queryFn: () => api<{ sessions: SessionInfo[] }>("/auth/sessions") });
export const usePasskeys = () =>
  useQuery({ queryKey: keys.passkeys, queryFn: () => api<{ passkeys: PasskeyInfo[] }>("/auth/passkeys") });
export const useSecurityLog = () =>
  useQuery({
    queryKey: keys.securityLog,
    queryFn: () => api<{ events: { event: string; at: string; ip: string | null; user_agent: string | null }[] }>("/account/security-log"),
  });

export function useUpdateProfile() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (patch: Partial<Profile> & { display_name?: string }) => api<User>("/profile", { method: "PATCH", body: patch }),
    onSuccess: (user) => {
      qc.setQueryData(keys.me, user);
      qc.invalidateQueries({ queryKey: keys.dashboard });
    },
  });
}

export function usePreviewPlan() {
  return useMutation({
    mutationFn: (input: PlanInput) =>
      api<{ summary: PlanSummary; first_workouts: Partial<Mission>[] }>("/plan/preview", { method: "POST", body: input }),
  });
}

export function useCreatePlan() {
  const qc = useQueryClient();
  const invalidate = useInvalidateGame();
  return useMutation({
    mutationFn: (input: PlanInput) => api<Plan>("/plan", { method: "POST", body: input }),
    onSuccess: async (plan) => {
      qc.setQueryData(keys.plan, plan);
      await qc.invalidateQueries({ queryKey: keys.me });
      await invalidate();
    },
  });
}

export function usePatchMission() {
  const invalidate = useInvalidateGame();
  return useMutation({
    mutationFn: ({ id, ...patch }: { id: string; date?: string; status?: "planned" | "skipped" | "done" }) =>
      api<Mission>(`/workouts/${id}`, { method: "PATCH", body: patch }),
    onSuccess: () => invalidate(),
  });
}

export function useSaveRun() {
  const invalidate = useInvalidateGame();
  return useMutation({
    mutationFn: (body: Record<string, unknown>) => api<RunSaveResponse>("/runs", { method: "POST", body }),
    onSuccess: () => invalidate(),
  });
}

export const useHangar = () => useQuery({ queryKey: keys.hangar, queryFn: () => api<Hangar>("/hangar") });

export function useHangarAction() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ action, code }: { action: "purchase" | "equip"; code: string }) =>
      api<Hangar>(`/hangar/${action}`, { method: "POST", body: { code } }),
    onSuccess: (h) => {
      qc.setQueryData(keys.hangar, h);
      void qc.invalidateQueries({ queryKey: keys.me });
      void qc.invalidateQueries({ queryKey: keys.dashboard });
    },
  });
}

export function useSaveCheckin() {
  const invalidate = useInvalidateGame();
  return useMutation({
    mutationFn: (body: { sleep: number; soreness: number; energy: number; pain: boolean; note?: string | null }) =>
      api<Recovery & { reward: Reward }>("/checkins/today", { method: "PUT", body }),
    onSuccess: () => invalidate(),
  });
}

export function useStorySeen() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (code: string) => api<{ story_seen: string[] }>("/story/seen", { method: "POST", body: { code } }),
    onSuccess: (r) => {
      qc.setQueryData<User | null>(keys.me, (u) => (u ? { ...u, profile: { ...u.profile, story_seen: r.story_seen } } : u));
    },
  });
}
