import SwiftUI

struct PopoverTopBar: View {
    @Environment(AppContainer.self) private var container
    @Environment(LayoutStore.self) private var layout
    @Environment(PopoverState.self) private var popover
    let screen: PopoverScreen

    @ViewBuilder
    var body: some View {
        switch screen {
        case .dashboard:
            CapsuleSegments(options: DashboardTab.allCases.map { ($0, $0.label) }, selection: Bindable(popover).dashboardTab, selectsOnPress: true)
                .padding(.horizontal, PanelMetrics.margin)
                .padding(.top, PanelMetrics.margin)
                .padding(.bottom, DashboardContentView.barGap)
        case .accounts:
            if let providerID = popover.customizeProviderID, let provider = layout.provider(id: providerID) {
                navigationBar {
                    AccountTitle(provider: provider)
                } trailing: {
                    logo(for: provider)
                }
            } else if let hubID = popover.customizeHubID, let hub = container.accounts.hubs.first(where: { $0.id == hubID }) {
                navigationBar {
                    Text(hub.host)
                        .truncationMode(.middle)
                } trailing: {
                    ProviderIcon(id: CLIProxyHub.markID, side: 22, inset: 0.04)
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                }
            } else {
                navigationBar {
                    Text("Accounts")
                } trailing: {
                    EmptyView()
                }
            }
        }
    }

    private func navigationBar<Title: View, Trailing: View>(
        @ViewBuilder title: () -> Title,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        ZStack {
            title()
                .font(.headline)
                .lineLimit(1)
                .padding(.horizontal, 40)
                .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                backButton
                Spacer(minLength: 8)
                trailing()
            }
        }
        .padding(.horizontal, PanelMetrics.margin)
        .frame(height: 36, alignment: .bottom)
        .frame(maxWidth: .infinity)
    }

    private var backButton: some View {
        Button {
            popover.back()
        } label: {
            Label("Back", systemImage: "chevron.backward")
                .labelStyle(.iconOnly)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.severityColor(.normal))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverTooltip(String(localized: "Back"))
        .accessibilityLabel("Back")
    }

    private func logo(for provider: Provider) -> some View {
        AccountIcon(provider: provider, side: 22, inset: 0.04)
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
    }
}


private struct AccountTitle: View {
    let provider: Provider

    @Environment(AccountRenameStore.self) private var renaming
    @State private var isHovered = false

    var body: some View {
        if let edit = renaming.edit, edit.providerID == provider.id {
            InlineRenameField(renaming: renaming, edit: edit)
                .multilineTextAlignment(.center)
        } else {
            Button {
                renaming.begin(provider.id)
            } label: {
                Text(provider.accountName)
                    .concealingAccountName(of: provider)
                    .hoverHighlight(isHovered)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .hoverTooltip(String(localized: "Rename Account"))
            .accessibilityLabel("\(provider.fullName), Rename Account")
        }
    }
}
