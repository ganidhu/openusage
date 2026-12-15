import SwiftUI

struct DashboardLiveRow: View {
    let line: DashboardLine
    /// Read only by the resets row, when it builds its detail.
    var resetClaim: () -> ResetClaimService? = { nil }
    var breakdown: UsageBreakdown?
    var productBreakdown: ProductShareBreakdown?
    var accountStatus = AccountStatus()
    var snapshotDate: Date?
    var onToggleMeterStyle: (() -> Void)?
    var onToggleResetDisplay: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var hover = HoverPopoverState()
    @State private var productHover = HoverPopoverState()

    var body: some View {
        Group {
            if line.data.resetsAt != nil || !line.data.expiriesAt.isEmpty {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    row(now: context.date)
                }
            } else {
                row(now: Date())
            }
        }
        .onDisappear {
            hover.dismiss()
            productHover.dismiss()
        }
    }

    private func row(now: Date) -> some View {
        DashboardMetricRow(
            model: line.data.dashboardRow(now: now),
            onToggleMeterStyle: line.data.hasMeterStyleToggle ? onToggleMeterStyle : nil,
            onToggleResetDisplay: onToggleResetDisplay,
            paceTooltip: line.data.paceTooltip(now: now),
            valueTooltip: line.data.meterStyleTooltip,
            resetTooltip: line.data.resetTooltip(now: now),
            figure: figure
        )
        .productShareDetail(activeProductBreakdown, hover: productHover)
    }

    private var activeProductBreakdown: ProductShareBreakdown? {
        guard line.data.resetsAt.map({ $0 > Date() }) ?? true else { return nil }
        return productBreakdown
    }

    private var figure: (AnyView) -> AnyView {
        if line.data.showsResetExpiries { return { AnyView(hoverTrigger($0) { resetsDetail }) } }
        if case let .window(window, _, _) = line.descriptor.historyRow {
            return {
                AnyView(hoverTrigger($0) {
                    UsageBreakdownDetail(
                        content: breakdown.map(UsageBreakdownDetail.Content.reported)
                            ?? .saved(window, figures: line.data.unboundedFigures, status: accountStatus, date: snapshotDate),
                        provider: provider,
                        onCopy: copy
                    )
                })
            }
        }
        return { $0 }
    }

    private var provider: Provider {
        Provider(id: line.descriptor.providerID, kind: line.descriptor.providerKind)
    }

    private func copy(_ breakdown: UsageBreakdown, showing figure: ModelFigure) -> Bool {
        let card = UsageBreakdownShareCard(provider: provider, breakdown: breakdown, figure: figure, appearance: colorScheme)
        return ShareCardRenderer.copy(card, named: line.descriptor.id)
    }

    private func hoverTrigger<Detail: View>(_ figure: AnyView, @ViewBuilder detail: @escaping () -> Detail) -> some View {
        Button(action: hover.openDetails) { figure }
            .buttonStyle(.plain)
            .accessibilityHint("Show details")
            .hoverHighlight(hover.overInline || hover.isPresented)
            .contentShape(Rectangle())
            .hoverDetail(hover, detail: detail)
    }

    private var resetsDetail: some View {
        RateLimitResetsDetail(data: line.data, service: resetClaim(), hover: hover)
            .padding(.vertical, 14)
    }
}

private extension View {
    /// A progress amount already toggles between used and left on click, so a product split opens by
    /// hovering anywhere on its row instead of taking over that click.
    @ViewBuilder
    func productShareDetail(_ breakdown: ProductShareBreakdown?, hover: HoverPopoverState) -> some View {
        if let breakdown {
            hoverDetail(hover) { ProductShareBreakdownDetail(breakdown: breakdown) }
        } else {
            self
        }
    }
}
