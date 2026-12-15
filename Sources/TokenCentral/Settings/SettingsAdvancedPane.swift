import AppKit
import SwiftUI

struct SettingsAdvancedPane: View {
    @Environment(AppContainer.self) private var container
    @AppStorage(LogLevelSetting.key) private var logLevel = LogLevelSetting.info
    @State private var commandLineTool = CommandLineToolInstaller()

    var body: some View {
        @Bindable var hideFromScreenShare = container.hideFromScreenShare

        SettingsPage(title: "Advanced", subtitle: "Privacy, the terminal helper, and diagnostic detail.") {
            #if TOKENCENTRAL_DEVELOPMENT
            DevelopmentDataSettings()
            #endif

            SettingsGroup("Privacy") {
                SettingsRow(icon: "eye.slash", title: "Privacy Mode", subtitle: "Hide usage and account names from screen recordings.") {
                    Toggle("Privacy Mode", isOn: $hideFromScreenShare.isEnabled)
                        .labelsHidden()
                }
                SettingsDivider()
                SettingsRow(icon: "hand.raised", title: "Help Make TokenCentral Better", subtitle: "Share additional anonymous usage stats that tell the team where to improve.") {
                    Toggle("Help Make TokenCentral Better", isOn: Binding(
                        get: { container.telemetry.isEnabled },
                        set: { container.telemetry.setEnabled($0) }
                    ))
                    .labelsHidden()
                }
            }

            SettingsGroup("Command Line") {
                SettingsRow(icon: "terminal", title: "Terminal Helper", verbatimSubtitle: cliSubtitle) {
                    switch commandLineTool.status {
                    case .installed:
                        Button("Uninstall") { commandLineTool.uninstall() }
                            .buttonStyle(TokenCentralSecondaryButtonStyle())
                    case .notInstalled, .linkedToAnotherCopy:
                        Button("Install…") { commandLineTool.install() }
                            .buttonStyle(TokenCentralKeycapPrimaryButtonStyle())
                    case .conflict:
                        Text("Unavailable")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SettingsGroup("Debug") {
                SettingsRow(icon: "ladybug", title: "Log Level", subtitle: "How much detail TokenCentral writes to the macOS log. Choose Debug while you reproduce a problem.") {
                    TokenCentralMenuPicker(options: LogLevelSetting.allCases, selection: $logLevel) { $0.label }
                }
            }
        }
        .onAppear { commandLineTool.refreshStatus() }
    }

    private var cliSubtitle: String {
        if commandLineTool.status == .conflict {
            return String(localized: "\(commandLineTool.destinationPath) already exists and wasn't installed by TokenCentral.")
        }
        if let errorMessage = commandLineTool.errorMessage {
            return errorMessage
        }
        if case .linkedToAnotherCopy = commandLineTool.status {
            return String(localized: "\(commandLineTool.destinationPath) points at another copy of TokenCentral. Install points it at this one.")
        }
        return String(localized: "Adds a global tokencentral command that prints the usage the app last fetched.")
    }
}
