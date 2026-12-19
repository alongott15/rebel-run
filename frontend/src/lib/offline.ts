/**
 * Offline support.
 * - Outbox: runs, guided sessions and fitness trials that couldn't be uploaded are queued in
 *   IndexedDB and synced later (idempotent thanks to client_id).
 * - Active run snapshot: iOS may reload a backgrounded web app; the tracker state is
 *   checkpointed so an interrupted run can be resumed.
 */
import { createStore, del, get, set } from "idb-keyval";
import { api, ApiError, NetworkError } from "./api";

const store = createStore("rebelrun", "kv");
const OUTBOX = "outbox";
const ACTIVE = "active-run";

export type OutboxKind = "run" | "session" | "trial";
const PATHS: Record<OutboxKind, string> = { run: "/runs", session: "/sessions", trial: "/forge/trials" };

/** Items queued before sessions and trials could be queued have no kind: they are runs. */
export interface QueuedItem { client_id: string; kind?: OutboxKind; body: Record<string, unknown>; queued_at: string }
export type QueuedRun = QueuedItem;

export async function outbox(): Promise<QueuedItem[]> {
  try {
    return (await get<QueuedItem[]>(OUTBOX, store)) ?? [];
  } catch {
    return [];
  }
}

export async function enqueue(kind: OutboxKind, body: Record<string, unknown>): Promise<void> {
  const items = await outbox();
  const id = String(body.client_id);
  if (!items.some((i) => i.client_id === id && (i.kind ?? "run") === kind)) {
    items.push({ client_id: id, kind, body, queued_at: new Date().toISOString() });
  }
  await set(OUTBOX, items, store);
}

export const enqueueRun = (body: Record<string, unknown>) => enqueue("run", body);

let syncing = false;

/** Upload queued items in the order they were recorded. Returns the kinds that were saved. */
export async function syncOutbox(): Promise<OutboxKind[]> {
  if (syncing || !navigator.onLine) return [];
  syncing = true;
  const saved: OutboxKind[] = [];
  try {
    let items = await outbox();
    for (const item of [...items]) {
      const kind = item.kind ?? "run";
      const same = (i: QueuedItem) => i.client_id === item.client_id && (i.kind ?? "run") === kind;
      try {
        await api(PATHS[kind], { method: "POST", body: item.body });
        saved.push(kind);
        items = items.filter((i) => !same(i));
      } catch (e) {
        if (e instanceof NetworkError) break;
        if (e instanceof ApiError && e.status === 401) break;
        if (e instanceof ApiError && e.status >= 400 && e.status < 500 && e.status !== 429) {
          items = items.filter((i) => !same(i)); // invalid forever: drop
        } else break;
      }
    }
    await set(OUTBOX, items, store);
  } finally {
    syncing = false;
  }
  return saved;
}

export async function saveActiveRun(snapshot: unknown): Promise<void> {
  try {
    await set(ACTIVE, snapshot, store);
  } catch {
    /* storage may be unavailable in private mode */
  }
}

export async function loadActiveRun<T>(): Promise<T | undefined> {
  try {
    return await get<T>(ACTIVE, store);
  } catch {
    return undefined;
  }
}

export async function clearActiveRun(): Promise<void> {
  try {
    await del(ACTIVE, store);
  } catch {
    /* ignore */
  }
}

export async function clearLocalData(): Promise<void> {
  try {
    await del(OUTBOX, store);
    await del(ACTIVE, store);
  } catch {
    /* ignore */
  }
}
