import Foundation

/// Reads OpenCode Console's usage export on UTC days. The export's 30-day range covers every history row in one call.
struct OpenCodeHistorySource: UsageHistorySource {
    var client: OpenCodeUsageClient
    var token: String
    var orgID: String?
    var accountID: String

    var calendar: Calendar { .utc }
    /// Hourly, so history adds one call an hour per account.
    var rereadsHourly: Bool { true }

    func read(_ days: [Date], asOf: Date) async -> (days: [Date: UsageDay], rateLimitedFor: TimeInterval?) {
        await readDays(days, label: "\(accountID) usage export", tag: LogTag.plugin("opencode"), rateLimitedAsOf: asOf, request: {
            try await client.fetchUsageExport(token: token, orgID: orgID, range: "30d")
        }, parse: OpenCodeUsageExport.days) { report, day in
            report[day] ?? OpenCodeUsageExport.quietDay
        }
    }
}
