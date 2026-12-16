import type { Account, Device, UsageDayRow } from "./api";

// Fixture data for ?demo=1, shaped like the wire format the macOS app pushes, so what you see in
// demo is what a real push renders as.

function dayOffset(back: number): string {
  return new Date(Date.now() - back * 86_400_000).toISOString().slice(0, 10);
}

export const demoDevices: Device[] = [
  { device_id: "macbook", name: "Ganidhu's MacBook Pro", platform: "macOS", last_seen_at: new Date().toISOString() },
];

export const demoAccounts: Account[] = [
  {
    account_key: "claude:acct-1",
    device_id: "macbook",
    provider_kind: "claude",
    display_name: "Claude · personal",
    plan: "Max 5x",
    updated_at: new Date().toISOString(),
    snapshot: {
      refreshed_at: new Date(Date.now() - 4 * 60_000).toISOString(),
      lines: [
        { type: "progress", label: "Session", used: 62, limit: 100, format: "percent", resetsAt: new Date(Date.now() + 2.5 * 3_600_000).toISOString(), periodDurationMs: 5 * 3_600_000 },
        { type: "progress", label: "Weekly", used: 34, limit: 100, format: "percent", resetsAt: new Date(Date.now() + 3.2 * 86_400_000).toISOString(), periodDurationMs: 7 * 86_400_000 },
        { type: "values", label: "Duet Credit", values: [{ number: 41, kind: "percent" }] },
        { type: "values", label: "Today", values: [{ number: 12.4, kind: "dollars" }, { number: 184_000, kind: "count", label: "tokens" }] },
        { type: "badge", label: "Extra Usage", text: "Off" },
      ],
    },
  },
  {
    account_key: "codex:acct-2",
    device_id: "macbook",
    provider_kind: "codex",
    display_name: "ChatGPT · work",
    plan: "Plus",
    updated_at: new Date().toISOString(),
    snapshot: {
      refreshed_at: new Date(Date.now() - 9 * 60_000).toISOString(),
      lines: [
        { type: "progress", label: "Session", used: 88, limit: 100, format: "percent", resetsAt: new Date(Date.now() + 41 * 60_000).toISOString(), periodDurationMs: 5 * 3_600_000 },
        { type: "progress", label: "Weekly", used: 47, limit: 100, format: "percent", resetsAt: new Date(Date.now() + 5.6 * 86_400_000).toISOString(), periodDurationMs: 7 * 86_400_000 },
        { type: "values", label: "Today", values: [{ number: 96_500, kind: "count", label: "tokens" }] },
        { type: "values", label: "Credits", values: [{ number: 320, kind: "count", label: "credits" }] },
      ],
    },
  },
  {
    account_key: "opencodeGo:acct-3",
    device_id: "macbook",
    provider_kind: "opencodeGo",
    display_name: "OpenCode Go",
    plan: null,
    updated_at: new Date().toISOString(),
    snapshot: {
      refreshed_at: new Date(Date.now() - 2 * 60_000).toISOString(),
      lines: [
        { type: "progress", label: "Session", used: 12, limit: 100, format: "percent", resetsAt: new Date(Date.now() + 4.1 * 3_600_000).toISOString(), periodDurationMs: 5 * 3_600_000 },
        { type: "progress", label: "Weekly", used: 51, limit: 100, format: "percent", resetsAt: new Date(Date.now() + 1.8 * 86_400_000).toISOString(), periodDurationMs: 7 * 86_400_000 },
        { type: "values", label: "Today", values: [{ number: 2.0, kind: "dollars" }, { number: 471, kind: "count", label: "tokens" }] },
        { type: "values", label: "Yesterday", values: [{ number: 3.0, kind: "dollars" }, { number: 320, kind: "count", label: "tokens" }] },
        { type: "values", label: "Last 30 Days", values: [{ number: 41.7, kind: "dollars" }, { number: 8_412_000, kind: "count", label: "tokens" }] },
      ],
    },
  },
];

export const demoHistory: UsageDayRow[] = [
  ...[28, 24, 21, 18, 14, 11, 9, 7, 5, 4, 3, 2, 1, 0].map((back, index) => ({
    account_key: "opencodeGo:acct-3",
    day: dayOffset(back),
    totals: { spend: 0.8 + ((index * 37) % 10) / 3, tokens: 200_000 + ((index * 9187) % 600_000), requests: 4 + ((index * 13) % 20) },
    by_model: null,
  })),
  ...[20, 15, 10, 6, 3, 1, 0].map((back, index) => ({
    account_key: "claude:acct-1",
    day: dayOffset(back),
    totals: { spend: 4.2 + ((index * 53) % 14) / 2, tokens: 1_200_000 + ((index * 424_242) % 4_000_000) },
    by_model: null,
  })),
];
