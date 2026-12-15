import Foundation

/// Whether the cross-provider Total Spend card shows at the top of All Usage. On by default;
/// the toggle sits in Settings → Display. Hiding it only affects the card — the per-account
/// history rows it aggregates stay wherever the user put them.
enum TotalSpendSetting {
    static let key = "showTotalSpend"
    /// The card's selected period (Today / Yesterday / 30 Days), persisted by `TotalSpendCard`.
    static let periodKey = "tokencentral.totalSpend.period"
    /// The card's selected metric (Cost / Cost/MTok / Tokens), persisted by `TotalSpendCard`.
    static let metricKey = "tokencentral.totalSpend.metric"
}
