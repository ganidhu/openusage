import Foundation

/// A provider-reported split of one usage window across products. Each share is part of the window's
/// usage, not a separate limit.
struct ProductShareBreakdown: Codable, Hashable, Sendable {
    struct Product: Codable, Hashable, Sendable {
        var key: String
        var name: String
        var sharePercent: Double
    }

    /// Whole-number shares of a handful of products can round a point or two away from 100.
    private static let compositionTolerancePercent = 2.0

    var products: [Product]
    var asOf: Date?
    var windowStartedAt: Date?

    static func parse(_ value: Any?) -> Self? {
        guard let object = value as? [String: Any], let rows = object["rows"] as? [Any], !rows.isEmpty else { return nil }
        var products: [Product] = []
        for row in rows {
            guard let entry = row as? [String: Any],
                  let share = ProviderParse.number(entry["percent"]), (0...100).contains(share)
            else { return nil }
            let name = ProviderParse.text(entry["display_name"])
            let key = ProviderParse.text(entry["key"]) ?? name.map(normalizedKey)
            guard let key, !key.isEmpty else { return nil }
            products.append(Product(key: key, name: name ?? key, sharePercent: share))
        }
        guard Set(products.map(\.key)).count == products.count,
              abs(products.reduce(0) { $0 + $1.sharePercent } - 100) <= compositionTolerancePercent
        else { return nil }
        let nonzero = products.filter { $0.sharePercent > 0 }.sorted { $0.sharePercent > $1.sharePercent }
        guard !nonzero.isEmpty else { return nil }
        return ProductShareBreakdown(
            products: nonzero,
            asOf: ProviderParse.date(object["as_of"]),
            windowStartedAt: ProviderParse.date(object["window_started_at"])
        )
    }

    private static func normalizedKey(_ name: String) -> String {
        name.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
    }
}
