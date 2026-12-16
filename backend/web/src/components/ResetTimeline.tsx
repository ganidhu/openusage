import type { Account } from "../api";
import { useState } from "react";
import { GanttAxis, GanttBars, GanttChart, GanttGrid, GanttLabels, GanttScaleToggle, GanttToday, GanttTooltip, type GanttScaleName } from "./charts/gantt";
import type { GanttConfig } from "./charts/gantt";

type RowInput = {
  id: string;
  name: string;
  segments: { start: Date; end: Date; kind: string; progress?: number }[];
};

// Quota-consumption kinds, colored like the dashboard's usage bars.
const CONFIG: GanttConfig = {
  ok: { label: "In plenty", color: "#34c759" },
  hot: { label: "Running low", color: "#ffd60a" },
  critical: { label: "Nearly used up", color: "#ff453a" },
  default: { color: "#4f8cff" },
};

function kindFor(consumption: number | null): string {
  if (consumption === null) return "default";
  if (consumption >= 0.9) return "critical";
  if (consumption >= 0.7) return "hot";
  return "ok";
}

// One row per progress metric with a known reset: the segment spans the full quota window and its
// fill is the consumed share, so a nearly full bar near its reset reads as pressure at a glance.
export function ResetTimeline({ accounts }: { accounts: Account[] }) {
  const [scale, setScale] = useState<GanttScaleName>("week");
  const now = Date.now();
  const rows: RowInput[] = [];
  for (const account of accounts) {
    for (const line of account.snapshot?.lines ?? []) {
      if (line.type !== "progress" || !line.resetsAt) continue;
      const resetAt = new Date(line.resetsAt).getTime();
      if (!Number.isFinite(resetAt) || resetAt < now - 60_000) continue;
      const duration = line.periodDurationMs ?? 0;
      const windowStart = duration > 0 ? resetAt - duration : now;
      const consumption = line.limit > 0 ? Math.min(1, line.used / line.limit) : null;
      rows.push({
        id: `${account.account_key}:${line.label}`,
        name: `${account.display_name} · ${line.label}`,
        segments: [
          {
            start: new Date(windowStart),
            end: new Date(resetAt),
            kind: kindFor(consumption),
            ...(consumption === null ? {} : { progress: consumption }),
          },
        ],
      });
    }
  }
  if (rows.length === 0) return null;
  rows.sort((a, b) => (a.segments[0].end as Date).getTime() - (b.segments[0].end as Date).getTime());

  return (
    <section className="timeline">
      <h2>Reset Timeline</h2>
      <div className="dark gantt-host">
        <div className="gantt-toolbar">
          <GanttScaleToggle value={scale} onValueChange={setScale} />
        </div>
        <GanttChart
          data={rows}
          config={CONFIG}
          scale={scale}
          onScaleChange={setScale}
          defaultRevealed
          rowHeight={36}
          barHeight={16}
          style={{ width: "100%" }}
        >
          <GanttLabels title="Metric" />
          <GanttAxis position="top" />
          <GanttAxis position="bottom" />
          <GanttToday />
          <GanttGrid />
          <GanttBars
            endLabel={(row) =>
              row.segments[0].end
                ? `Resets ${new Intl.DateTimeFormat("en-US", { month: "short", day: "numeric" }).format(row.segments[0].end)}`
                : ""
            }
          />
          <GanttTooltip />
        </GanttChart>
      </div>
    </section>
  );
}
