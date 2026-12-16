import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { beginSignIn, completeSignIn, currentSession, signOut, type Session } from "./auth";
import { fetchHistory, fetchLatest, type Account, type Device, type UsageDayRow } from "./api";
import { MetricLineView } from "./components/MetricLineView";
import { HistoryChart } from "./components/HistoryChart";
import { demoAccounts, demoDevices, demoHistory } from "./demo";
import { ResetTimeline } from "./components/ResetTimeline";
import { SpendShare } from "./components/SpendShare";

function timeAgo(iso: string): string {
  const seconds = Math.max(0, (Date.now() - new Date(iso).getTime()) / 1000);
  if (seconds < 60) return "just now";
  if (seconds < 3600) return `${Math.floor(seconds / 60)}m ago`;
  if (seconds < 86400) return `${Math.floor(seconds / 3600)}h ago`;
  return `${Math.floor(seconds / 86400)}d ago`;
}

const PROVIDER_NAMES: Record<string, string> = {
  claude: "Claude",
  codex: "ChatGPT",
  opencode: "OpenCode",
  opencodeGo: "OpenCode",
  cursor: "Cursor",
  amp: "Amp",
  copilot: "Copilot",
  devin: "Devin",
  grok: "Grok",
  muse: "Muse",
  ollama: "Ollama",
  openrouter: "OpenRouter",
  zai: "Z.ai",
  antigravity: "Antigravity",
};

function AccountCard({ account, history }: { account: Account; history: UsageDayRow[] }) {
  const rows = history.filter((row) => row.account_key === account.account_key);
  const refreshed = account.snapshot?.refreshed_at ?? account.updated_at;
  return (
    <div className="card">
      <div className="card-head">
        <span className="name">{account.display_name}</span>
        {account.plan && <span className="plan">{account.plan}</span>}
      </div>
      <div className="meta">
        {PROVIDER_NAMES[account.provider_kind] ?? account.provider_kind} · updated {timeAgo(refreshed)}
      </div>
      {(account.snapshot?.lines ?? []).map((line, index) => (
        <MetricLineView key={`${line.label}-${index}`} line={line} />
      ))}
      {rows.length > 0 && <HistoryChart rows={rows} />}
    </div>
  );
}

function kpiFmt(value: number, money: boolean): string {
  if (money) return `$${value.toFixed(2)}`;
  if (value >= 1_000_000) return `${(value / 1_000_000).toFixed(1)}M`;
  if (value >= 1000) return `${Math.round(value / 1000)}k`;
  return String(Math.round(value));
}

// The header band: cross-account totals at a glance — the spend ring beside KPI tiles —
// so the page leads with the numbers instead of dropping straight into sections.
function Overview({ accounts, history, deviceCount }: { accounts: Account[]; history: UsageDayRow[]; deviceCount: number }) {
  const cutoffDate = new Date(Date.now() - 29 * 86_400_000);
  const cutoff = `${cutoffDate.getFullYear()}-${String(cutoffDate.getMonth() + 1).padStart(2, "0")}-${String(cutoffDate.getDate()).padStart(2, "0")}`;
  let spend = 0;
  let tokens = 0;
  let requests = 0;
  for (const row of history) {
    if (row.day < cutoff) continue;
    spend += row.totals.spend ?? 0;
    tokens += row.totals.tokens ?? 0;
    requests += row.totals.requests ?? 0;
  }
  const tiles: { label: string; value: string }[] = [];
  if (spend > 0) tiles.push({ label: "spend · 30 days", value: kpiFmt(spend, true) });
  if (tokens > 0) tiles.push({ label: "tokens · 30 days", value: kpiFmt(tokens, false) });
  if (requests > 0) tiles.push({ label: "requests · 30 days", value: kpiFmt(requests, false) });
  tiles.push({ label: accounts.length === 1 ? "account" : "accounts", value: String(accounts.length) });
  if (deviceCount > 1) tiles.push({ label: "devices", value: String(deviceCount) });

  return (
    <section className="overview">
      <div className="overview-ring">
        <SpendShare accounts={accounts} history={history} />
      </div>
      <div className="overview-kpis">
        {tiles.map((tile) => (
          <div key={tile.label} className="kpi">
            <div className="kpi-value">{tile.value}</div>
            <div className="kpi-label">{tile.label}</div>
          </div>
        ))}
      </div>
    </section>
  );
}

// The header's actions live behind one overflow menu instead of a growing row of buttons.
// The menu leads with the signed-in identity, then the actions; arrows move between the
// items and Escape or a pick returns focus to the trigger.
function HeaderMenu({ name, email, onRefresh, onSignOut }: { name?: string; email?: string; onRefresh: () => void; onSignOut: () => void }) {
  const [open, setOpen] = useState(false);
  const wrap = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const items = useRef<(HTMLButtonElement | null)[]>([]);
  useEffect(() => {
    if (!open) return;
    items.current[0]?.focus();
    const close = (event: MouseEvent) => {
      if (!wrap.current?.contains(event.target as Node)) {
        setOpen(false);
        trigger.current?.focus();
      }
    };
    document.addEventListener("mousedown", close);
    return () => document.removeEventListener("mousedown", close);
  }, [open]);
  const dismiss = (refocus = true) => {
    setOpen(false);
    if (refocus) trigger.current?.focus();
  };
  const run = (action: () => void) => () => {
    dismiss();
    action();
  };
  const onItemKeyDown = (event: React.KeyboardEvent, index: number) => {
    if (event.key === "Escape") {
      event.preventDefault();
      dismiss();
    } else if (event.key === "ArrowDown") {
      event.preventDefault();
      items.current[(index + 1) % items.current.length]?.focus();
    } else if (event.key === "ArrowUp") {
      event.preventDefault();
      items.current[(index - 1 + items.current.length) % items.current.length]?.focus();
    }
  };
  return (
    <div className="menu-wrap" ref={wrap}>
      <button
        className="menu-button"
        aria-label="More actions"
        aria-expanded={open}
        ref={trigger}
        onClick={() => setOpen((value) => !value)}
        onKeyDown={(event) => {
          if (event.key === "Escape") dismiss(false);
        }}
      >
        …
      </button>
      {open && (
        <div className="menu-pop" role="menu">
          <div className="menu-identity">
            <span className="menu-identity-name">{name ?? email ?? "Signed in"}</span>
            {email && name && <span className="menu-identity-email">{email}</span>}
          </div>
          <button
            role="menuitem"
            ref={(el) => {
              items.current[0] = el;
            }}
            onKeyDown={(event) => onItemKeyDown(event, 0)}
            onClick={run(onRefresh)}
          >
            Refresh
          </button>
          <button
            role="menuitem"
            className="danger"
            ref={(el) => {
              items.current[1] = el;
            }}
            onKeyDown={(event) => onItemKeyDown(event, 1)}
            onClick={run(onSignOut)}
          >
            Sign out
          </button>
        </div>
      )}
    </div>
  );
}

const demoMode = new URLSearchParams(window.location.search).has("demo");

export default function App() {
  const [session, setSession] = useState<Session | null>(demoMode ? { accessToken: "demo", scope: "", name: "Demo User", email: "demo@tokencentral.app" } : currentSession());
  const [accounts, setAccounts] = useState<Account[]>([]);
  const [devices, setDevices] = useState<Device[]>([]);
  const [history, setHistory] = useState<UsageDayRow[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [signingIn, setSigningIn] = useState(false);

  useEffect(() => {
    if (demoMode) {
      setAccounts(demoAccounts);
      setDevices(demoDevices);
      setHistory(demoHistory);
      setLoading(false);
      return;
    }
    completeSignIn()
      .then((established) => {
        if (established) setSession(established);
      })
      .catch((err) => setError(err instanceof Error ? err.message : String(err)))
      .finally(() => setLoading(false));
  }, []);

  const load = useCallback(
    async (token: string) => {
      try {
        setError(null);
        const [latest, historyResult] = await Promise.all([fetchLatest(token), fetchHistory(token, 30)]);
        setAccounts(latest.accounts);
        setDevices(latest.devices);
        setHistory(historyResult.days);
      } catch (err) {
        if (err instanceof Error && err.message === "unauthorized") {
          signOut();
          setSession(null);
          return;
        }
        setError(err instanceof Error ? err.message : String(err));
      }
    },
    [],
  );

  useEffect(() => {
    if (!session || demoMode) return;
    void load(session.accessToken);
    const interval = setInterval(() => void load(session.accessToken), 60_000);
    return () => clearInterval(interval);
  }, [session, load]);

  const grouped = useMemo(() => {
    const groups = new Map<string, Account[]>();
    for (const account of accounts) {
      const key = account.device_id;
      groups.set(key, [...(groups.get(key) ?? []), account]);
    }
    return [...groups.entries()].map(([deviceId, rows]) => ({
      device: devices.find((d) => d.device_id === deviceId),
      deviceId,
      rows,
    }));
  }, [accounts, devices]);

  if (loading) return <div className="spinner">Loading…</div>;

  if (!session) {
    return (
      <div className="signin">
        <h2>TokenCentral</h2>
        <p>Sign in with your GAK account to see your AI usage limits from every Mac running TokenCentral.</p>
        {error && <div className="error-banner">{error}</div>}
        <button
          className="primary"
          disabled={signingIn}
          onClick={() => {
            setSigningIn(true);
            void beginSignIn().catch((err) => {
              setError(err instanceof Error ? err.message : String(err));
              setSigningIn(false);
            });
          }}
        >
          Sign in with GAK
        </button>
      </div>
    );
  }

  return (
    <>
      <header>
        <div>
          <h1>
            TokenCentral
            <span className="subtitle">web sync</span>
          </h1>
        </div>
        <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
          <HeaderMenu
            name={session.name}
            email={session.email}
            onRefresh={() => void load(session.accessToken)}
            onSignOut={() => {
              signOut();
              setSession(null);
            }}
          />
        </div>
      </header>
      <main>
        {error && <div className="error-banner">{error}</div>}
        <Overview accounts={accounts} history={history} deviceCount={devices.length} />
        <ResetTimeline accounts={accounts} />
        {accounts.length === 0 && !error && (
          <div className="empty-state">
            Nothing here yet.
            <br />
            Open TokenCentral on your Mac, sign in to Sync in Settings, and your usage shows up here.
          </div>
        )}
        {grouped.map(({ device, deviceId, rows }) => (
          <section key={deviceId}>
            <div className="section-title">
              {device?.name ?? "Unknown device"} · last seen {device ? timeAgo(device.last_seen_at) : "—"}
            </div>
            <div className="grid">
              {rows.map((account) => (
                <AccountCard key={account.account_key} account={account} history={history} />
              ))}
            </div>
          </section>
        ))}
      </main>
    </>
  );
}
