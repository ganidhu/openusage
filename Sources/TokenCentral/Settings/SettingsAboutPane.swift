import AppKit
import SwiftUI

struct SettingsAboutPane: View {
    var openURL: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }

    @Environment(UpdaterController.self) private var updater

    var body: some View {
        SettingsPage(title: "About", subtitle: "Version details, updates, and the small print.") {
            SettingsGroup("TokenCentral") {
                SettingsRow(icon: "info.circle", title: "Version", subtitle: "The build running on this Mac.") {
                    Text(AppInfo.version)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(TokenCentralSettingsTheme.secondaryText)
                        .textSelection(.enabled)
                }
                SettingsDivider()
                SettingsRow(icon: "arrow.down.circle", title: "Updates") {
                    Button("Check for Updates…") { updater.checkForUpdates() }
                        .buttonStyle(TokenCentralKeycapPrimaryButtonStyle())
                        .disabled(!updater.canCheckForUpdates)
                }
                SettingsDivider()
                SettingsRow(icon: "doc.plaintext", title: "About Panel", subtitle: "Credits and acknowledgments.") {
                    Button("Open…") { AboutPanel.present() }
                        .buttonStyle(TokenCentralSecondaryButtonStyle())
                }
            }

            SettingsGroup("Links") {
                SettingsRow(icon: "globe", title: "Website") {
                    Button("Open…") { openURL(URL(string: "https://ganidhu.github.io/tokencentral/")!) }
                        .buttonStyle(TokenCentralSecondaryButtonStyle())
                }
                SettingsDivider()
                SettingsRow(icon: "chevron.left.forwardslash.chevron.right", title: "Source Code", subtitle: "TokenCentral is a fork of OpenUsage.") {
                    Button("Open…") { openURL(URL(string: "https://github.com/ganidhu/tokencentral")!) }
                        .buttonStyle(TokenCentralSecondaryButtonStyle())
                }
            }
        }
    }
}
