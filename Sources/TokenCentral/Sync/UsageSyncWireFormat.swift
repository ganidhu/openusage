import Foundation

/// The stable JSON the sync backend and web dashboard speak. Deliberately separate from the app's
/// `Codable` shapes, so renaming a Swift case or enum key never breaks the wire.
enum UsageSyncWireFormat {
    static func payload(
        deviceID: String,
        deviceName: String,
        appVersion: String,
        snapshots: [(accountKey: String, providerKind: String, snapshot: ProviderSnapshot)]
    ) throws -> Data {
        let formatter = ISO8601DateFormatter()
        let accounts: [[String: Any]] = snapshots.map { entry in
            var account: [String: Any] = [
                "key": entry.accountKey,
                "providerKind": entry.providerKind,
                "displayName": entry.snapshot.displayName,
                "lines": entry.snapshot.lines.map(lineJSON),
                "refreshedAt": formatter.string(from: entry.snapshot.refreshedAt)
            ]
            account["plan"] = entry.snapshot.plan
            if let history = entry.snapshot.usageHistory {
                account["history"] = ["days": historyJSON(history)]
            }
            return account
        }
        let payload: [String: Any] = [
            "device": [
                "deviceId": deviceID,
                "name": deviceName,
                "platform": "macOS",
                "appVersion": appVersion
            ],
            "accounts": accounts
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
    }

    private static func lineJSON(_ line: MetricLine) -> [String: Any] {
        let formatter = ISO8601DateFormatter()
        switch line {
        case .progress(let label, let used, let limit, let format, let resetsAt, let periodDurationMs):
            var json: [String: Any] = [
                "type": "progress",
                "label": label,
                "used": used,
                "limit": limit,
                "format": formatName(format)
            ]
            if case .currency(let code) = format { json["currencyCode"] = code }
            if case .count(let suffix) = format { json["unitSuffix"] = suffix }
            json["resetsAt"] = resetsAt.map(formatter.string(from:))
            json["periodDurationMs"] = periodDurationMs
            return json
        case .values(let label, let values, let expiriesAt):
            return [
                "type": "values",
                "label": label,
                "values": values.map { value in
                    [
                        "number": value.number,
                        "kind": kindName(value.kind),
                        "label": value.label as Any,
                        "currencyCode": value.currencyCode as Any
                    ] as [String: Any]
                },
                "expiriesAt": expiriesAt.map(formatter.string(from:))
            ]
        case .badge(let label, let text):
            return ["type": "badge", "label": label, "text": text]
        }
    }

    private static func formatName(_ format: ProgressFormat) -> String {
        switch format {
        case .percent: "percent"
        case .dollars: "dollars"
        case .currency: "currency"
        case .count: "count"
        }
    }

    private static func kindName(_ kind: MetricKind) -> String {
        switch kind {
        case .percent: "percent"
        case .dollars: "dollars"
        case .count: "count"
        }
    }

    /// Day keys in the history's own calendar, so a UTC-day export stays on its UTC day.
    private static func historyJSON(_ history: UsageHistory) -> [String: Any] {
        let formatter = DateFormatter()
        formatter.calendar = history.calendar
        formatter.timeZone = history.calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        var days: [String: Any] = [:]
        for (dayStart, day) in history.days {
            var entry: [String: Any] = ["totals": totalsJSON(day.totals)]
            if let byModel = day.byModel {
                entry["byModel"] = byModel.mapValues(totalsJSON)
            }
            days[formatter.string(from: dayStart)] = entry
        }
        return days
    }

    private static func totalsJSON(_ totals: UsageTotals) -> [String: Double] {
        var json: [String: Double] = [:]
        for (measure, value) in totals.values { json[measure.rawValue] = value }
        return json
    }
}
