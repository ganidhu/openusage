import { useMemo, useState } from "react";
import type { Account, UsageDayRow } from "../api";
import { PieChart } from "./charts/pie-chart";
import { PieCenter } from "./charts/pie-center";
import { PieSlice } from "./charts/pie-slice";

type Measure = "spend" | "tokens";

const PALETTE = [
  "#4f8cff",
  "#34c759",
  "#ffd60a",
  "#ff9f0a",
  "#ff453a",
  "#bf5af2",
  "#64d2ff",
  "#98989d",
];

function fmt(value: number, measure: Measure): string {
  if (measure === "spend") return `$${value.toFixed(2)}`;
  if (value >= 1_000_000) return `${(value / 1_000_000).toFixed(1)}M`;
  if (value >= 1000) return `${Math.round(value / 1000)}k`;
  return String(Math.round(value));
}

// Cross-account share of the last 30 days, mirroring the mac app's Total Spend ring: one slice per
// account reporting the measure, ranked legend, total in the center. Accounts that report nothing
// for the measure simply don't take part — subscription providers never report cost, and mixing
// units in one ring would compare unrelated quantities.
export function SpendShare({ accounts, history }: { accounts: Account[]; history: UsageDayRow[] }) {
  const [measure, setMeasure] = useState<Measure>("spend");
  const [hovered, setHovered] = useState<number | null>(null);

  // The history endpoint's ?days=30 spans 31 calendar dates (30 days ago through today);
  // the account strips and this ring both mean the last 30 including today. Rows are
  // labeled with the syncing Mac's local dates, so the cutoff is computed in local time
  // too — a UTC cutoff shifts the window by up to a day for most timezones.
  const cutoffDate = new Date(Date.now() - 29 * 86_400_000);
  const cutoff = `${cutoffDate.getFullYear()}-${String(cutoffDate.getMonth() + 1).padStart(2, "0")}-${String(cutoffDate.getDate()).padStart(2, "0")}`;
  const slicesFor = (key: Measure) => {
    const totals = new Map<string, number>();
    for (const row of history) {
      if (row.day < cutoff) continue;
      const value = row.totals[key];
      if (value == null || value <= 0) continue;
      totals.set(row.account_key, (totals.get(row.account_key) ?? 0) + value);
    }
    return [...totals.entries()]
      .map(([accountKey, value]) => ({
        key: accountKey,
        value,
        name: accounts.find((account) => account.account_key === accountKey)?.display_name ?? accountKey,
      }))
      .filter((slice) => slice.value > 0)
      .sort((a, b) => b.value - a.value);
  };

  const slices = useMemo(() => slicesFor(measure), [history, accounts, measure]);
  // Hiding the whole section when one measure is thin would take the toggle with it,
  // locking the other measure out even when it has plenty to compare.
  const otherMeasure: Measure = measure === "spend" ? "tokens" : "spend";
  const otherSlices = useMemo(() => slicesFor(otherMeasure), [history, accounts, otherMeasure]);

  if (slices.length < 2 && otherSlices.length < 2) return null;
  const total = slices.reduce((sum, slice) => sum + slice.value, 0);

  return (
    <section className="spend-share">
      <div className="spend-share-head">
        <h2>{measure === "spend" ? "Total Spend" : "Total Tokens"}</h2>
        <div className="measure-toggle">
          <button className={measure === "spend" ? "active" : ""} onClick={() => setMeasure("spend")}>
            Cost
          </button>
          <button className={measure === "tokens" ? "active" : ""} onClick={() => setMeasure("tokens")}>
            Tokens
          </button>
        </div>
      </div>
      <div className="dark spend-share-body">
        {slices.length < 2 ? (
          <div className="spend-share-empty">
            Not enough {measure === "spend" ? "cost" : "token"} data to compare yet — try the other measure.
          </div>
        ) : null}
        <div className="spend-share-chart" style={slices.length < 2 ? { display: "none" } : undefined}>
          <PieChart
            data={slices.map((slice, index) => ({
              label: slice.name,
              value: slice.value,
              color: PALETTE[index % PALETTE.length],
            }))}
            innerRadius={64}
            padAngle={0.02}
            cornerRadius={4}
            hoveredIndex={hovered}
            onHoverChange={setHovered}
            size={220}
          >
            {slices.map((slice, index) => (
              <PieSlice key={slice.key} index={index} />
            ))}
            <PieCenter
              defaultLabel="30 days"
              prefix={measure === "spend" ? "$" : ""}
              formatOptions={{ notation: "compact" }}
            />
          </PieChart>
        </div>
        <ul className="spend-share-legend" style={slices.length < 2 ? { display: "none" } : undefined}>
          {slices.map((slice, index) => (
            <li
              key={slice.key}
              className={hovered === index ? "hovered" : ""}
              onMouseEnter={() => setHovered(index)}
              onMouseLeave={() => setHovered(null)}
            >
              <span className="dot" style={{ background: PALETTE[index % PALETTE.length] }} />
              <span className="legend-name">{slice.name}</span>
              <span className="legend-value">
                {fmt(slice.value, measure)} · {Math.round((slice.value / total) * 100)}%
              </span>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
