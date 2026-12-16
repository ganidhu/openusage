import AppKit
import KeyboardShortcuts
import SwiftUI

struct SettingsGeneralPane: View {
    var openURL: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }

    @Environment(AppContainer.self) private var container
    @Environment(PopoverState.self) private var popover
    @Environment(UpdaterController.self) private var updater
    @AppStorage(AppearanceSetting.key) private var appearance = AppearanceSetting.system
    @AppStorage(TimeFormatSetting.key) private var timeFormat = TimeFormatSetting.auto
    @AppStorage(DashboardTab.defaultKey) private var defaultTab = DashboardTab.priority
    @State private var launchAtLogin = LaunchAtLoginSetting()

    var body: some View {
        SettingsPage(title: "General", subtitle: "Set how TokenCentral starts, looks, and keeps your usage in sync.") {
            SettingsGroup("Startup") {
                SettingsRow(icon: "power", title: "Launch at Login", verbatimSubtitle: launchAtLogin.errorMessage) {
                    Toggle("Launch at Login", isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.update(to: $0) }
                    ))
                    .labelsHidden()
                }
                SettingsDivider()
                SettingsRow(icon: "rectangle.2.swap", title: "Default Tab", subtitle: "The dashboard tab the popover opens on.") {
                    TokenCentralMenuPicker(options: DashboardTab.allCases, selection: $defaultTab) { $0.label }
                        .onChange(of: defaultTab) { _, newValue in popover.dashboardTab = newValue }
                }
                SettingsDivider()
                SettingsRow(icon: "command", title: "Global Shortcut", subtitle: "Show or hide the popover from anywhere.") {
                    Group {
                        if AppNotifications.isRunningUnderTests {
                            Text(KeyboardShortcuts.getShortcut(for: .togglePopover)?.description ?? "None")
                                .foregroundStyle(.secondary)
                        } else {
                            KeyboardShortcuts.Recorder(for: .togglePopover)
                        }
                    }
                }
            }

            SettingsGroup("Appearance") {
                SettingsRow(icon: "paintbrush", title: "Theme") {
                    TokenCentralMenuPicker(options: AppearanceSetting.allCases, selection: $appearance) { $0.label }
                        .onChange(of: appearance) { AppearanceSetting.applyCurrent() }
                }
                SettingsDivider()
                SettingsRow(icon: "clock", title: "Time Format") {
                    TokenCentralMenuPicker(options: TimeFormatSetting.allCases, selection: $timeFormat) { $0.label }
                }
            }

            syncGroup
            updatesGroup
        }
        .onAppear { launchAtLogin.refreshStatus() }
    }

    @ViewBuilder
    private var syncGroup: some View {
        SettingsGroup("Sync") {
            switch container.syncStore.signInState {
            case .signedOut:
                SettingsRow(icon: "arrow.triangle.2.circlepath", title: "Sync to Web", verbatimSubtitle: syncSubtitle) {
                    Button("Sign In with GAK…") { container.syncStore.signIn(openURL: openURL) }
                        .buttonStyle(TokenCentralKeycapPrimaryButtonStyle())
                }
            case .awaitingApproval(let userCode, let verificationURL):
                SettingsRow(icon: "arrow.triangle.2.circlepath", title: "Sign-in Code", verbatimSubtitle: syncSubtitle) {
                    HStack(spacing: 8) {
                        Text(userCode)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                        Button("Open GAK…") { openURL(verificationURL) }
                            .buttonStyle(TokenCentralKeycapPrimaryButtonStyle())
                        Button("Cancel") { container.syncStore.cancelSignIn() }
                            .buttonStyle(TokenCentralSecondaryButtonStyle())
                    }
                }
            case .signedIn(let userName):
                SettingsRow(icon: "arrow.triangle.2.circlepath", title: "Sync to Web", verbatimSubtitle: syncStatusSubtitle(userName)) {
                    Button("Sign Out") { container.syncStore.signOut() }
                        .buttonStyle(TokenCentralSecondaryButtonStyle())
                }
            }
        }
    }

    private var syncSubtitle: String? {
        container.syncStore.errorMessage ?? String(localized: "Push your usage to the web dashboard with your GAK account.")
    }

    private func syncStatusSubtitle(_ userName: String?) -> String {
        if container.syncStore.pushing { return String(localized: "Signed in as \(userName ?? "GAK") — syncing…") }
        if let lastPushAt = container.syncStore.lastPushAt {
            return String(localized: "Signed in as \(userName ?? "GAK") — last synced \(lastPushAt.formatted(.relative(presentation: .named))).")
        }
        return String(localized: "Signed in as \(userName ?? "GAK").")
    }

    @ViewBuilder
    private var updatesGroup: some View {
        @Bindable var updater = updater
        SettingsGroup("Updates") {
            SettingsRow(icon: "arrow.triangle.2.circlepath", title: "Check Automatically") {
                Toggle("Check Automatically", isOn: $updater.automaticallyChecksForUpdates)
                    .labelsHidden()
                    .disabled(!updater.isActive)
            }
            SettingsDivider()
            SettingsRow(icon: "flask", title: "Beta Updates", subtitle: "Get early access builds before they go stable.") {
                Toggle("Beta Updates", isOn: $updater.betaChannelEnabled)
                    .labelsHidden()
                    .disabled(!updater.isActive)
            }
            SettingsDivider()
            SettingsRow(icon: "arrow.down.circle", title: "Update Now") {
                Button("Check for Updates…") { updater.checkForUpdates() }
                    .buttonStyle(TokenCentralKeycapPrimaryButtonStyle())
                    .disabled(!updater.canCheckForUpdates)
            }
        }
    }
}
