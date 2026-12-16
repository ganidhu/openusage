import SwiftUI

/// A provider-reported split of a usage window across products, drawn as text so the shares never read as limits.
struct ProductShareBreakdownDetail: View {
    let breakdown: ProductShareBreakdown

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Share of This Week's Usage")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 2) {
                ForEach(breakdown.products, id: \.key) { product in
                    HStack(spacing: 8) {
                        Text(product.name)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                        Text(MetricFormatter.number(product.sharePercent, kind: .percent, style: .row))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .font(.system(size: 12))
                    .frame(minHeight: 18)
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Shares of this week's usage, as Anthropic reports them. They are not separate limits.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(UsageBreakdownDetail.padding)
        .frame(width: UsageBreakdownDetail.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .presentationBackground(Theme.panelBody)
    }
}
