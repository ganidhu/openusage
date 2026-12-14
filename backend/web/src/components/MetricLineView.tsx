import type { MetricLine, MetricValue } from "../api";

function formatNumber(n: number): string {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`;
  if (n >= 10_000) return `${Math.round(n / 1_000)}k`;
  return n % 1 === 0 ? n.toLocaleString() : n.toFixed(2);
}

function formatValue(value: MetricValue): string {
  if (value.kind === "dollars") {
    const symbol = value.currencyCode && value.currencyCode !== "USD" ? `${value.currencyCode} ` : "$";
    return `${symbol}${value.number % 1 === 0 ? value.number : value.number.toFixed(2)}`;
  }
  if (value.kind === "percent") return `${Math.round(value.number)}%`;
  const suffix = value.label ? ` ${value.label}` : "";
  return `${formatNumber(value.number)}${suffix}`;
}

function barClass(used: number, limit: number): string {
  if (limit <= 0) return "ok";
  const ratio = used / limit;
  if (ratio >= 0.95) return "maxed";
  if (ratio >= 0.8) return "hot";
  if (ratio >= 0.5) return "warn";
  return "ok";
}

function progressText(line: Extract<MetricLine, { type: "progress" }>): string {
  if (line.format === "percent") return `${Math.round((line.used / Math.max(line.limit, 1)) * 100)}%`;
  if (line.format === "dollars" || line.format === "currency") {
    const symbol = line.format === "currency" && line.currencyCode && line.currencyCode !== "USD" ? `${line.currencyCode} ` : "$";
    return `${symbol}${line.used.toFixed(2)} of ${symbol}${line.limit.toFixed(2)}`;
  }
  const suffix = line.unitSuffix ? ` ${line.unitSuffix}` : "";
  return `${formatNumber(line.used)} of ${formatNumber(line.limit)}${suffix}`;
}

export function MetricLineView({ line }: { line: MetricLine }) {
  if (line.type === "progress") {
    const ratio = line.limit > 0 ? Math.min(line.used / line.limit, 1) : 0;
    return (
      <div className="line">
        <div className="line-head">
          <span className="line-label">{line.label}</span>
          <span className="line-value">{progressText(line)}</span>
        </div>
        <div className="bar">
          <div className={`fill ${barClass(line.used, line.limit)}`} style={{ width: `${ratio * 100}%` }} />
        </div>
      </div>
    );
  }
  if (line.type === "values") {
    return (
      <div className="line">
        <div className="line-head">
          <span className="line-label">{line.label}</span>
          <span className="values-text">{line.values.map(formatValue).join(" · ")}</span>
        </div>
      </div>
    );
  }
  return (
    <div className="line">
      <div className="line-head">
        <span className="line-label">{line.label}</span>
        <span className="badge-text">{line.text}</span>
      </div>
    </div>
  );
}
