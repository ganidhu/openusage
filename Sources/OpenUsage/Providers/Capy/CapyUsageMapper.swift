import Foundation

enum CapyUsageMapper {
    /// The credit line, or nil when the organization has no credit balance (unlimited, or a
    /// project-scoped key the balance endpoint refuses). Never throws for those shapes: a missing
    /// balance is not a failed reading.
    static func balanceLines(_ body: Data) -> [MetricLine] {
        guard let root = ProviderParse.jsonObject(body) else { return [] }
        if root["unlimited"] as? Bool == true {
            return [.badge(label: "Credit Balance", text: String(localized: "Unlimited"))]
        }
        guard let remaining = ProviderParse.number(root["remainingDollars"]) else { return [] }
        return [.values(
            label: "Credit Balance",
            values: [MetricValue(number: max(0, remaining), kind: .dollars)]
        )]
    }
}
