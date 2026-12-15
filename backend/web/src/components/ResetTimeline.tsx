import type { Account } from "../api";

type Row = {
  accountKey: string;
  accountName: string;
  providerKind: string;
  label: string;
  windowStart: number;
  resetAt: number;
  used: number;
  limit: number;
};

function gapText(ms: number): string {
  if (ms <= 0) return "resetting";
  const minutes = Math.floor(ms / 60_000);
  const days = Math.floor(minutes / 1440);
  const hours = Math.floor((minutes % 1440) / 60);
  if (days > 0) return `${days}d ${hours}h left`;
  if (hours > 0) return `${hours}h ${minutes % 60}m left`;
  return `${minutes}m left`;
}

function dayLabel(ms: number): string {
  return new Date(ms).toLocaleDateString(undefined, { month: "short", day: "numeric" });
}

// One row per progress metric with a known reset, laid out like a timeline: the full window as a
// dim track, the still-open part solid, and a shared now-line across every row.
export function ResetTimeline({ accounts }: { accounts: Account[] }) {
  const now = Date.now();
  const rows: Row[] = [];
  for (const account of accounts) {
    for (const line of account.snapshot?.lines ?? []) {
      if (line.type !== "progress" || !line.resetsAt) continue;
      const resetAt = new Date(line.resetsAt).getTime();
      if (!Number.isFinite(resetAt) || resetAt < now - 60_000) continue;
      const duration = line.periodDurationMs ?? 0;
      rows.push({
        accountKey: account.account_key,
        accountName: account.display_name,
        providerKind: account.provider_kind,
        label: line.label,
        windowStart: duration > 0 ? resetAt - duration : now,
        resetAt,
        used: line.used,
        limit: line.limit,
      });
    }
  }
  if (rows.length === 0) return null;
  rows.sort((a, b) => a.resetAt - b.resetAt);

  const axisStart = now - 6 * 3_600_000;
  const axisEnd = Math.max(...rows.map((row) => row.resetAt)) + 2 * 3_600_000;
  const span = axisEnd - axisStart;
  const at = (ms: number) => `${(100 * (ms - axisStart)) / span}%`;
  const width = (from: number, to: number) => `${(100 * (to - from)) / span}%`;

  const dayTicks: number[] = [];
  const firstMidnight = new Date(now);
  firstMidnight.setHours(24, 0, 0, 0);
  for (let tick = firstMidnight.getTime(); tick < axisEnd; tick += 86_400_000) dayTicks.push(tick);

  return (
    <section className="timeline">
      <h2>Reset Timeline</h2>
      <div className="timeline-grid">
        <div className="timeline-axis">
          <span className="axis-spacer" />
          <div className="axis-track">
            {dayTicks.map((tick) => (
              <span key={tick} className="axis-tick" style={{ left: at(tick) }}>
                {dayLabel(tick)}
              </span>
            ))}
          </div>
        </div>
        {rows.map((row, index) => {
          const open = Math.max(row.windowStart, now);
          const ratio = row.limit > 0 ? row.used / row.limit : 0;
          const tone = ratio >= 1 ? "crit" : ratio >= 0.9 ? "warn" : "ok";
          return (
            <div className="timeline-row" key={`${row.accountKey}:${row.label}:${index}`}>
              <span className="timeline-name">
                {row.accountName} · {row.label}
              </span>
              <div className="timeline-track">
                <div className="timeline-window" style={{ left: at(Math.max(row.windowStart, axisStart)), width: width(Math.max(row.windowStart, axisStart), row.resetAt) }} />
                <div className={`timeline-open ${tone}`} style={{ left: at(open), width: width(open, row.resetAt) }} />
                <div className="timeline-reset" style={{ left: at(row.resetAt) }} />
                <span className="timeline-gap" style={{ left: at(row.resetAt) }}>
                  {gapText(row.resetAt - now)}
                </span>
              </div>
            </div>
          );
        })}
        <div className="timeline-nowline" style={{ left: `calc(220px + (100% - 220px) * ${(now - axisStart) / span})` }} />
      </div>
    </section>
  );
}
