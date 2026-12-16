import type { UsageDayRow } from "../api";
import { ComposedChart } from "./charts/composed-chart";
import { SeriesBar } from "./charts/series-bar";
import { XAxis } from "./charts/x-axis";
import { Grid } from "./charts/grid";
import { ChartTooltip } from "./charts/tooltip";

// A 30-day bar chart of one measure across an account's usage export rows. Defaults to tokens,
// falls back to spend, then requests — whatever the provider reports.
export function HistoryChart({ rows, measure }: { rows: UsageDayRow[]; measure?: string }) {
  // One measure for the whole chart: mixing tokens on one day with requests on another would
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

  const data: Record<string, unknown>[] = [];
  const today = new Date();
  // Rows are labeled with the syncing Mac's local dates, so the chart's day keys are
  // computed in local time too — a UTC key shifts every bar by up to a day.
  const localKey = (date: Date) =>
    `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
  for (let i = 29; i >= 0; i--) {
    const date = new Date(today.getTime() - i * 86_400_000);
    const day = localKey(date);
    // Noon anchors every bar squarely inside its day regardless of the viewer's timezone.
    const at = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12);
    data.push({ date: at, day, value: byDay.get(day) ?? 0 });
  }
  if (!data.some((row) => (row.value as number) > 0)) return null;

  const isMoney = key === "spend";

  return (
    <div className="history-chart">
      <ComposedChart data={data} xDataKey="date" aspectRatio="" margin={{ top: 8, right: 2, bottom: 32, left: 2 }} style={{ width: "100%", height: 170 }}>
        <Grid numTicksRows={3} vertical={false} />
        <SeriesBar dataKey="value" radius={2} fill="var(--accent)" />
        <XAxis numTicks={4} />
        <ChartTooltip
          rows={(point) => {
            const value = point.value as number;
            const label = isMoney
              ? `$${value.toFixed(2)}`
              : value >= 1_000_000
                ? `${(value / 1_000_000).toFixed(1)}M`
                : value >= 1000
                  ? `${Math.round(value / 1000)}k`
                  : String(Math.round(value));
            return [{ color: "var(--accent)", label: isMoney ? "spend" : key, value: label }];
          }}
        />
      </ComposedChart>
    </div>
  );
}
