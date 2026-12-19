/**
 * Minimal API client.
 * - Session lives in an httpOnly cookie the JS can't read (XSS can't steal it).
 * - Every mutating request echoes the readable CSRF cookie in X-CSRF-Token.
 */

export class ApiError extends Error {
  status: number;
  code: string;
  fields?: Record<string, string[]>;
  retryAfter?: number;
  constructor(status: number, code: string, message: string, fields?: Record<string, string[]>, retryAfter?: number) {
    super(message);
    this.status = status;
    this.code = code;
    this.fields = fields;
    this.retryAfter = retryAfter;
  }
}

export class NetworkError extends Error {
  constructor() {
    super("No signal from base — check your connection.");
  }
}

function readCookie(name: string): string | null {
  for (const part of document.cookie.split(";")) {
    const [k, ...v] = part.trim().split("=");
    if (k === name) return decodeURIComponent(v.join("="));
  }
  return null;
}

export function csrfToken(): string {
  return readCookie("__Host-rebelrun_csrf") ?? readCookie("rebelrun_csrf") ?? "";
}

/* Free servers sleep when idle; the first request can take most of a minute. Tell the pilot. */
const SLOW_AFTER_MS = 4000;
let slowCount = 0;
const slowListeners = new Set<(waking: boolean) => void>();

function setSlow(delta: 1 | -1) {
  const before = slowCount > 0;
  slowCount = Math.max(0, slowCount + delta);
  if (before !== slowCount > 0) slowListeners.forEach((l) => l(slowCount > 0));
}

/** Subscribe to "a request has been waiting a while" (the server is probably waking up). */
export function onServerWaking(listener: (waking: boolean) => void): () => void {
  slowListeners.add(listener);
  listener(slowCount > 0);
  return () => slowListeners.delete(listener);
}

interface Options {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE";
  body?: unknown;
  form?: FormData;
  signal?: AbortSignal;
}

async function raw<T>(path: string, opts: Options): Promise<T> {
  const method = opts.method ?? "GET";
  const headers: Record<string, string> = { Accept: "application/json" };
  let body: BodyInit | undefined;
  if (method !== "GET") headers["X-CSRF-Token"] = csrfToken();
  if (opts.form) body = opts.form;
  else if (opts.body !== undefined) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(opts.body);
  }
  let res: Response;
  let slow = false;
  const timer = setTimeout(() => { slow = true; setSlow(1); }, SLOW_AFTER_MS);
  try {
    res = await fetch(`/api${path}`, { method, headers, body, credentials: "same-origin", signal: opts.signal, cache: "no-store" });
  } catch (e) {
    if ((e as Error).name === "AbortError") throw e;
    throw new NetworkError();
  } finally {
    clearTimeout(timer);
    if (slow) setSlow(-1);
  }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const retry = Number(res.headers.get("Retry-After")) || undefined;
    throw new ApiError(res.status, data.error ?? "error", data.message ?? `Request failed (${res.status})`, data.fields, retry);
  }
  return data as T;
}

export async function api<T>(path: string, opts: Options = {}): Promise<T> {
  try {
    return await raw<T>(path, opts);
  } catch (e) {
    // If the CSRF cookie went stale (e.g. session expired in another tab), refresh it once and retry.
    if (e instanceof ApiError && e.status === 403 && /CSRF/i.test(e.message) && opts.method && opts.method !== "GET") {
      await raw("/auth/config", {});
      return raw<T>(path, opts);
    }
    throw e;
  }
}

export function errorMessage(e: unknown): string {
  if (e instanceof ApiError || e instanceof NetworkError) return e.message;
  if (e instanceof Error && e.name === "NotAllowedError") return "Cancelled — no passkey was used.";
  return "Something went wrong. Try again.";
}
