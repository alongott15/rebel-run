import { createContext, useCallback, useContext, useEffect, type ReactNode } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { api, ApiError } from "../lib/api";
import { keys } from "../lib/queries";
import { clearLocalData, syncOutbox } from "../lib/offline";
import type { User } from "../lib/types";

interface AuthValue {
  user: User | null;
  loading: boolean;
  error: unknown;
  setUser: (u: User | null) => void;
  logout: () => Promise<void>;
  refetch: () => void;
}

const Ctx = createContext<AuthValue | null>(null);

async function fetchMe(): Promise<User | null> {
  try {
    return await api<User>("/auth/me");
  } catch (e) {
    if (e instanceof ApiError && e.status === 401) return null;
    throw e;
  }
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const qc = useQueryClient();
  const { data, isLoading, error, refetch } = useQuery({ queryKey: keys.me, queryFn: fetchMe, staleTime: 5 * 60_000, retry: 1 });
  const user = data ?? null;

  const setUser = useCallback((u: User | null) => qc.setQueryData(keys.me, u), [qc]);

  const logout = useCallback(async () => {
    try {
      await api("/auth/logout", { method: "POST" });
    } finally {
      await clearLocalData();
      qc.clear();
      qc.setQueryData(keys.me, null);
    }
  }, [qc]);

  // Apply the pilot's blade colour to the whole UI.
  useEffect(() => {
    document.documentElement.dataset.blade = user?.profile.blade_color ?? "cyan";
  }, [user?.profile.blade_color]);

  // Keep the server's notion of "today" in the pilot's time zone.
  useEffect(() => {
    if (!user) return;
    const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    if (tz && tz !== user.profile.timezone) {
      api<User>("/profile", { method: "PATCH", body: { timezone: tz } })
        .then((u) => {
          qc.setQueryData(keys.me, u);
          qc.invalidateQueries({ queryKey: keys.dashboard });
        })
        .catch(() => undefined);
    }
  }, [user, qc]);

  // Flush runs recorded offline.
  useEffect(() => {
    if (!user) return;
    const flush = () =>
      syncOutbox().then((saved) => {
        if (saved.length) {
          ["dashboard", "plan", "game", "stats", "runs", "forge", "training-sessions", "report"].forEach((k) =>
            qc.invalidateQueries({ queryKey: [k] }));
        }
      });
    void flush();
    window.addEventListener("online", flush);
    return () => window.removeEventListener("online", flush);
  }, [user, qc]);

  return (
    <Ctx.Provider value={{ user, loading: isLoading, error, setUser, logout, refetch: () => void refetch() }}>
      {children}
    </Ctx.Provider>
  );
}

export function useAuth(): AuthValue {
  const v = useContext(Ctx);
  if (!v) throw new Error("useAuth outside AuthProvider");
  return v;
}

export function useUser(): User {
  const { user } = useAuth();
  if (!user) throw new Error("useUser requires a signed-in pilot");
  return user;
}
