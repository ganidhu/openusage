import SwiftUI

struct SettingsSidebarView: View {
    @Binding var selection: SettingsSection
    @State private var hoveredSection: SettingsSection?
    @Namespace private var selectionAnimation

    private let appSections: [SettingsSection] = [
        .general, .display
    ]
    private let behaviorSections: [SettingsSection] = [
        .alerts, .advanced
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brandHeader

            navigationGroup("TOKENCENTRAL", sections: appSections)
            navigationGroup("BEHAVIOR", sections: behaviorSections)
                .padding(.top, 12)

            Spacer(minLength: 20)

            sidebarButton(.about)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            TokenCentralSettingsTheme.sidebar
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 11) {
            TokenCentralBrandMark(size: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text("TokenCentral")
                    .font(.system(size: 14.5, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(TokenCentralSettingsTheme.primaryText)
                Text("SETTINGS")
                    .font(.system(size: 8.5, weight: .bold))
                    .tracking(1.25)
                    .foregroundStyle(TokenCentralSettingsTheme.tertiaryText)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 48)
        .padding(.bottom, 28)
    }

    private func navigationGroup(_ label: LocalizedStringKey, sections: [SettingsSection]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(1.15)
                .foregroundStyle(TokenCentralSettingsTheme.tertiaryText)
                .padding(.horizontal, 9)
                .padding(.bottom, 2)

            ForEach(sections) { section in
                if section.isAvailable {
                    sidebarButton(section)
                } else {
                    comingSoonRow(section)
                }
            }
        }
    }

    private func comingSoonRow(_ section: SettingsSection) -> some View {
        HStack(spacing: 8) {
            Image(systemName: section.icon)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(TokenCentralSettingsTheme.secondaryText)
                .frame(width: 16, height: 16)

            Text(section.title)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(TokenCentralSettingsTheme.primaryText.opacity(0.74))
                .lineLimit(1)

            Spacer(minLength: 6)

            Text("(Releasing Soon!)")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(TokenCentralSettingsTheme.tertiaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
        .opacity(0.52)
        .allowsHitTesting(false)
    }

    private func sidebarButton(_ section: SettingsSection) -> some View {
        let isSelected = selection == section
        let isHovered = hoveredSection == section
        let isAccount = section == .about

        let rowHeight: CGFloat = isAccount ? 42 : 28
        let hSpacing: CGFloat = isAccount ? 10 : 8
        let iconFontSize: CGFloat = isAccount ? 11.5 : 13
        let iconWeight: Font.Weight = isAccount ? .semibold : .regular
        let iconFrame: CGFloat = isAccount ? 22 : 16
        let titleFontSize: CGFloat = isAccount ? 12.5 : 13
        let titleWeight: Font.Weight = isSelected
            ? (isAccount ? .semibold : .medium)
            : (isAccount ? .medium : .regular)
        let horizontalPadding: CGFloat = isAccount ? 10 : 8
        let railWidth: CGFloat = isAccount ? 3 : 2.5
        let railHeight: CGFloat = isAccount ? 16 : 12
        let cornerRadius: CGFloat = isAccount ? 14 : 7
        let shadowRadius: CGFloat = isAccount ? 8 : 4
        let shadowY: CGFloat = isAccount ? 3 : 1

        return Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                selection = section
            }
        } label: {
            HStack(spacing: hSpacing) {
                Image(systemName: section.icon)
                    .font(.system(size: iconFontSize, weight: iconWeight))
                    .foregroundStyle(
                        isSelected
                            ? TokenCentralSettingsTheme.selectedSidebarText
                            : TokenCentralSettingsTheme.secondaryText
                    )
                    .frame(width: iconFrame, height: iconFrame)

                Text(section.title)
                    .font(.system(size: titleFontSize, weight: titleWeight))
                    .foregroundStyle(
                        isSelected
                            ? TokenCentralSettingsTheme.selectedSidebarText
                            : TokenCentralSettingsTheme.primaryText.opacity(0.74)
                    )

                Spacer(minLength: 0)

                if isSelected {
                    Capsule(style: .continuous)
                        .fill(TokenCentralSettingsTheme.sidebarSelectionRail)
                        .frame(width: railWidth, height: railHeight)
                        .matchedGeometryEffect(id: "selectionRail", in: selectionAnimation)
                }
            }
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(TokenCentralSettingsTheme.selectedSidebarFill)
                        .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
                        }
                        .shadow(color: .black.opacity(0.035), radius: shadowRadius, y: shadowY)
                        .matchedGeometryEffect(id: "selectionBackground", in: selectionAnimation)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(TokenCentralSettingsTheme.sidebarHoverFill)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredSection = hovering ? section : nil
            }
        }
    }

}
