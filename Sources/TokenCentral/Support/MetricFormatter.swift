import Foundation

enum MetricFormatter {
    enum Style {
        case tray
        case row
        /// Tooltips and bounded headlines: every digit, grouped.
        case full
    }

    private static let locale = Locale(identifier: "en_US")

    static func number(_ value: Double, kind: MetricKind, style: Style, currencyCode: String? = nil) -> String {
        switch kind {
        case .percent:
            return "\(Int(ProviderParse.clampPercent(value).rounded()))%"
        case .dollars:
            let code = currencyCode ?? "USD"
            let symbol = Locale(identifier: "en_US@currency=\(code)").currencySymbol ?? code
            if abs(value) >= 1000, style != .full {
                return symbol + value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
            }
            switch style {
            case .tray:
                let digits = value != 0 && abs(value) < 1 ? 2 : 0
                return symbol + value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
            case .row:
                let whole = (value * 100).rounded().truncatingRemainder(dividingBy: 100) == 0
                return value.formatted(.currency(code: code).precision(.fractionLength(whole ? 0 : 2)).locale(locale))
            case .full:
                return value.formatted(.currency(code: code).precision(.fractionLength(2)).locale(locale))
            }
        case .count:
            if style != .full, abs(value) >= 1000 {
                return value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
            }
            if style == .full {
                return value.formatted(.number.precision(.fractionLength(0...1)).grouping(.automatic).locale(locale))
            }
            return value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        }
    }

    /// Dollars per million tokens for legends and tooltips — dollar formatting plus a fixed `/MTok`
    /// suffix so those one-line surfaces never drift.
    static func costPerMtok(_ value: Double, style: Style) -> String {
        number(value, kind: .dollars, style: style) + "/MTok"
    }

    /// The Total Spend ring's two-line center: a short primary on top and a quiet unit underneath so
    /// Cost/MTok doesn't cram `/MTok` into the hole.
    struct TotalSpendRingCenter: Equatable {
        let primary: String
        let unit: String
    }

    static func totalSpendRingCenter(_ value: Double, metric: TotalSpendMetric) -> TotalSpendRingCenter {
        switch metric {
        case .cost:
            return TotalSpendRingCenter(primary: number(value, kind: .dollars, style: .tray), unit: String(localized: "dollars"))
        case .tokens:
            return tokenRingCenter(value)
        case .costPerMtok:
            return TotalSpendRingCenter(primary: costPerMtokRingPrimary(value), unit: "MTok")
        }
    }

    /// Dollar-rate figure for the Cost/MTok hole — `$` plus two decimals under 1k, abbreviated above.
    private static func costPerMtokRingPrimary(_ value: Double) -> String {
        if abs(value) >= 1000 {
            return "$" + value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
        }
        return number(value, kind: .dollars, style: .row)
    }

    /// Token totals put the magnitude word on the second line (`461.8` / `million`) so the hole
    /// stays short even when the total runs past a billion.
    private static func tokenRingCenter(_ value: Double) -> TotalSpendRingCenter {
        let magnitude = abs(value)
        if magnitude >= 1_000_000_000 {
            let scaled = value / 1_000_000_000
            return TotalSpendRingCenter(
                primary: scaled.formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
                unit: String(localized: "billion")
            )
        }
        if magnitude >= 1_000_000 {
            let scaled = value / 1_000_000
            return TotalSpendRingCenter(
                primary: scaled.formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
                unit: String(localized: "million")
            )
        }
        if magnitude >= 1_000 {
            let scaled = value / 1_000
            return TotalSpendRingCenter(
                primary: scaled.formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
                unit: String(localized: "thousand")
            )
        }
        return TotalSpendRingCenter(
            primary: value.formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
            unit: String(localized: "tokens")
        )
    }

    static func string(for value: MetricValue, style: Style) -> String {
        let text = number(value.number, kind: value.kind, style: style, currencyCode: value.currencyCode)
        guard let label = value.label, !label.isEmpty else { return text }
        return "\(text) \(label.localized)"
    }
}
