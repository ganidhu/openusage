import SwiftUI

struct SettingsRootView: View {
    @State private var selection = SettingsSection.general
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue
    @AppStorage("settingsTransparencyEnabled") private var transparencyEnabled = false
    @AppStorage("settingsGlassTintStrength") private var glassTintStrength = 1.0
    @AppStorage("settingsGlassCanvasOpacity") private var glassCanvasOpacity = 0.28
    @AppStorage("settingsGlassSidebarOpacity") private var glassSidebarOpacity = 0.25
    @AppStorage("settingsGlassCardOpacity") private var glassCardOpacity = 0.44
    @AppStorage("settingsGlassControlOpacity") private var glassControlOpacity = 0.58
    @AppStorage("settingsGlassSelectionOpacity") private var glassSelectionOpacity = 0.52
    @AppStorage("settingsLiquidGlassAmount") private var liquidGlassAmount = 0.0
    @AppStorage("settingsLiquidGlassStyle") private var liquidGlassStyle = 0.0
    @AppStorage("settingsLiquidGlassTint") private var liquidGlassTint = 0.0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            windowShellBackground

            if transparencyEnabled {
                // AGENTS: Do not paint a different fill on only the 236pt sidebar
                // column. The main panel is a 28pt-rounded inset card; chrome
                // shows through those leading corners. A darker/lighter sidebar
                // than that chrome creates a vertical divider at the join, with
                // and without transparency. Darken via sidebarChromeWash (hole
                // matches the panel). Keep the wash constant through the sidebar
                // plus leading corner radii; fade only after that. Never flatten
                // the panel's leading corners to hide the seam.
                sidebarChromeWash
            }

            HStack(spacing: 0) {
                SettingsSidebarView(selection: selectionBinding)
                    .frame(width: 236)
                    .frame(maxHeight: .infinity)

                workspaceSurface
                    .padding(.top, 12)
                    .padding(.trailing, 12)
                    .padding(.bottom, 12)
            }
        }
        .frame(minWidth: 940, idealWidth: 1060, minHeight: 640, idealHeight: 740)
        .ignoresSafeArea()
        .preferredColorScheme(AppAppearance(rawValue: appAppearance)?.colorScheme)
        .tint(TokenCentralSettingsTheme.limeCream)
        .toggleStyle(TokenCentralToggleStyle())
        .environment(\.controlActiveState, .active)
        .opacity(glassRefreshOpacity)
        .onAppear {
            TokenCentralSettingsTheme.migrateGlassProfilesIfNeeded()
            revealPendingSection()
        }
        .onReceive(NotificationCenter.default.publisher(for: .tokenCentralRevealSettingsPane)) { note in
            if let raw = note.object as? String, let section = SettingsSection(rawValue: raw) {
                selection = section
            }
        }
    }

    private func revealPendingSection() {
        guard let pending = SettingsDeepLink.pendingSection, pending.isAvailable else { return }
        selection = pending
        SettingsDeepLink.pendingSection = nil
    }

    private var selectionBinding: Binding<SettingsSection> {
        Binding(
            get: { selection },
            set: { newValue in
                guard newValue != selection, newValue.isAvailable else { return }
                selection = newValue
            }
        )
    }

    private var sidebarChromeWash: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(chromeWashFill(width: geo.size.width))
        }
        .mask {
            Rectangle()
                .overlay(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .padding(.top, 12)
                        .padding(.trailing, 12)
                        .padding(.bottom, 12)
                        .padding(.leading, 236)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
        }
        .allowsHitTesting(false)
    }

    private func chromeWashFill(width: CGFloat) -> AnyShapeStyle {
        if colorScheme == .dark {
            return AnyShapeStyle(Color.black.opacity(0.42))
        }
        let taupe = Color(red: 213.0 / 255.0, green: 214.0 / 255.0, blue: 208.0 / 255.0)
        let hold = min((236 + 40) / max(width, 1), 0.72)
        return AnyShapeStyle(
            LinearGradient(
                stops: [
                    .init(color: taupe.opacity(0.48), location: 0),
                    .init(color: taupe.opacity(0.48), location: hold),
                    .init(color: taupe.opacity(0.12), location: 1)
                ],
                startPoint: .leading,
                endPoint: .topTrailing
            )
        )
    }

    @ViewBuilder
    private var windowShellBackground: some View {
        if transparencyEnabled {
            SettingsGlassBackground()
            TokenCentralSettingsTheme.windowShell
            TokenCentralSettingsTheme.glassTint
        } else {
            TokenCentralSettingsTheme.windowShell
        }
    }

    private var workspaceSurface: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

        return ZStack {
            TokenCentralSettingsTheme.canvas

            ZStack {
                settingsPage
                    .id(selection)
                    .transition(pageTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .transaction { transaction in
                if transaction.animation != nil {
                    transaction.animation = pageAnimation
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .overlay {
            if !transparencyEnabled {
                shape
                    .stroke(TokenCentralSettingsTheme.workspaceBorder, lineWidth: 1)
            }
        }
        .shadow(
            color: transparencyEnabled ? .clear : TokenCentralSettingsTheme.workspaceShadow,
            radius: 8,
            y: 2
        )
    }

    @ViewBuilder
    private var settingsPage: some View {
        Group {
            switch selection {
            case .general: SettingsGeneralPane()
            case .display: SettingsDisplayPane()
            case .alerts: SettingsAlertsPane()
            case .advanced: SettingsAdvancedPane()
            case .about: SettingsAboutPane()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var glassRefreshOpacity: Double {
        _ = glassTintStrength
        _ = glassCanvasOpacity
        _ = glassSidebarOpacity
        _ = glassCardOpacity
        _ = glassControlOpacity
        _ = glassSelectionOpacity
        _ = liquidGlassAmount
        _ = liquidGlassStyle
        _ = liquidGlassTint
        return 1
    }

    private var pageAnimation: Animation {
        if reduceMotion {
            return .easeOut(duration: 0.14)
        }
        return .smooth(duration: 0.36)
    }

    private var pageTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .modifier(
                active: SettingsPageDissolveEffect(progress: 0),
                identity: SettingsPageDissolveEffect(progress: 1)
            ),
            removal: .modifier(
                active: SettingsPageDissolveEffect(progress: 0),
                identity: SettingsPageDissolveEffect(progress: 1)
            )
        )
    }
}

private struct SettingsPageDissolveEffect: ViewModifier {
    var progress: Double

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .saturation(progress)
    }
}
