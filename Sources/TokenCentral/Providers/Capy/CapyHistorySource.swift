import Foundation

/// Reads Capy's billed usage in UTC days from the series API: one window covering every due day,
/// rows split by billing item so a day's models break down.
struct CapyHistorySource: UsageHistorySource {
    var client: CapyUsageClient
    var apiKey: String
    var accountID: String

    var calendar: Calendar { .utc }
    /// Hourly, so history adds one call an hour per account.
    var rereadsHourly: Bool { true }

    func read(_ days: [Date], asOf: Date) async -> (days: [Date: UsageDay], rateLimitedFor: TimeInterval?) {
        guard let oldest = days.last, let newest = days.first else { return ([:], nil) }
        let formatter = ISO8601DateFormatter()
        let from = formatter.string(from: oldest)
        let to = formatter.string(from: calendar.date(byAdding: .day, value: 1, to: newest) ?? newest)
        return await readDays(days, label: "\(accountID) usage history", tag: LogTag.plugin("capy"), rateLimitedAsOf: asOf, request: {
            try await client.fetchUsageSeries(apiKey: apiKey, from: from, to: to)
        }, parse: { Self.days($0, calendar: calendar) }) { read, day in
            // The request covered these dates even when Capy supplied no row for one of them.
            read[day] ?? UsageDay(totals: UsageTotals())
        }
    }

    /// Every row bucketed by its UTC day, or nil when any row is malformed, so a read is never partly used.
    /// Rows carry no figures when everything is zero, and the series simply omits quiet days.
    static func days(_ body: Data, calendar: Calendar) -> [Date: UsageDay]? {
        guard let root = ProviderParse.jsonObject(body), let items = root["items"] as? [Any] else { return nil }
        var days: [Date: UsageDay] = [:]
        for rawItem in items {
            guard let item = rawItem as? [String: Any],
                  let start = ProviderParse.date(item["start"]),
                  calendar.startOfDay(for: start) == start
            else { return nil }
            let totals = totals(item)
            var day = days[start] ?? UsageDay(totals: UsageTotals())
            day.totals = day.totals.adding(totals)
            if let dimensions = item["dimensions"] as? [String: Any],
               dimensions["itemType"] as? String == "llm",
               let model = (dimensions["label"] as? String ?? dimensions["model"] as? String)?.nilIfEmpty {
                var byModel = day.byModel ?? [:]
                byModel[model] = (byModel[model] ?? UsageTotals()).adding(totals)
                day.byModel = byModel
            }
            days[start] = day
        }
        return days
    }

    /// `billedDollars` is what the credit was charged; tokens are input plus output plus cached input,
    /// which Capy counts apart from input.
    private static func totals(_ item: [String: Any]) -> UsageTotals {
        var totals = UsageTotals()
        if let billed = ProviderParse.number(item["billedDollars"]), billed > 0 {
            totals.values[.spend] = billed
        }
        if let tokens = item["tokens"] as? [String: Any] {
            let input = ProviderParse.number(tokens["inputTokens"]) ?? 0
            let output = ProviderParse.number(tokens["outputTokens"]) ?? 0
            let cacheRead = ProviderParse.number(tokens["cacheReadTokens"]) ?? 0
            let cacheWrite = ProviderParse.number(tokens["cacheWriteTokens"]) ?? 0
            if input > 0 { totals.values[.inputTokens] = input }
            if output > 0 { totals.values[.outputTokens] = output }
            if cacheRead > 0 { totals.values[.cacheReadTokens] = cacheRead }
            if cacheWrite > 0 { totals.values[.cacheWriteTokens] = cacheWrite }
            let total = input + output + cacheRead + cacheWrite
            if total > 0 { totals.values[.tokens] = total }
        }
        return totals
    }
}
