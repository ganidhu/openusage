import type { UsageDayRow } from "../api";

// A 30-day bar strip of one measure across an account's usage export rows. Defaults to tokens,
// falls back to spend, then requests — whatever the provider reports.
export function HistoryChart({ rows, measure }: { rows: UsageDayRow[]; measure?: string }) {
  // One measure for the whole strip: mixing tokens on one day with requests on another would
  // compare unrelated quantities against a shared peak. Days missing the measure read as zero.
  const preferred = measure ?? "tokens";
  const keys = [preferred, "tokens", "spend", "requests"];
  const key = keys.find((candidate) => rows.some((row) => (row.totals[candidate] ?? 0) > 0));
  if (!key) return null;

  const byDay = new Map<string, number>();
  for (const row of rows) {
    const value = row.totals[key];
    if (value != null) byDay.set(row.day, (byDay.get(row.day) ?? 0) + value);
  }

  const days: { day: string; value: number }[] = [];
  const today = new Date();
  // Rows are labeled with the syncing Mac's local dates, so the strip's day keys are
  // computed in local time too — a UTC key shifts every bar by up to a day.
  const localKey = (date: Date) =>
    `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
  for (let i = 29; i >= 0; i--) {
    const date = new Date(today.getTime() - i * 86_400_000);
    days.push({ day: localKey(date), value: byDay.get(localKey(date)) ?? 0 });
  }
  const max = Math.max(...days.map((d) => d.value), 0);
  if (max <= 0) return null;

  const isMoney = key === "spend";
  const fmt = (n: number) =>
    isMoney ? `$${n.toFixed(2)}` : n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1000 ? `${Math.round(n / 1000)}k` : String(Math.round(n));

  return (
    <div className="chart-wrap">
      <div className="chart-row">
        {days.map(({ day, value }) => (
          <div
            key={day}
            className={`chart-bar ${value === 0 ? "empty" : ""}`}
            style={{ height: `${Math.max((value / max) * 100, value > 0 ? 6 : 2)}%` }}
            title={`${day}: ${fmt(value)}`}
          />
        ))}
      </div>
      <div className="chart-labels">
        <span>{days[0]?.day.slice(5)}</span>
        <span>{fmt(max)} peak</span>
        <span>today</span>
      </div>
    </div>
  );
}
