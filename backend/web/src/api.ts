import { config } from "./config";

export type MetricValue = { number: number; kind: string; label?: string | null; currencyCode?: string | null };

export type MetricLine =
  | { type: "progress"; label: string; used: number; limit: number; format: string; currencyCode?: string | null; unitSuffix?: string | null; resetsAt?: string | null; periodDurationMs?: number | null }
  | { type: "values"; label: string; values: MetricValue[]; expiriesAt?: string[] }
  | { type: "badge"; label: string; text: string };

export type Account = {
  account_key: string;
  device_id: string;
  provider_kind: string;
  display_name: string;
  plan: string | null;
  updated_at: string;
  snapshot: { lines: MetricLine[]; refreshed_at: string } | null;
};

export type Device = { device_id: string; name: string; platform: string; last_seen_at: string };

export type UsageDayRow = {
  account_key: string;
  day: string;
  totals: Record<string, number>;
  by_model: Record<string, Record<string, number>> | null;
};

async function call<T>(token: string, path: string): Promise<T> {
  const response = await fetch(`${config.syncBase}${path}`, {
    headers: { Authorization: `Bearer ${token}`, "X-GAK-Client-ID": config.webClientId },
  });
  const body = await response.json();
  if (!response.ok || !body.ok) {
    if (response.status === 401) throw new Error("unauthorized");
    throw new Error(body?.error ?? `Request failed (${response.status})`);
  }
  return body as T;
}

export async function fetchLatest(token: string): Promise<{ accounts: Account[]; devices: Device[] }> {
  return call(token, "/latest");
}

export async function fetchHistory(token: string, days = 30): Promise<{ days: UsageDayRow[] }> {
  return call(token, `/history?days=${days}`);
}
