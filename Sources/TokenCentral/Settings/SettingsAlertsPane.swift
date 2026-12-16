import AppKit
import SwiftUI

struct SettingsAlertsPane: View {
    var openURL: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
    var notifications = AppNotifications.shared

    @Environment(WidgetDataStore.self) private var dataStore
    @AppStorage(PaceMilestone.critical.settingKey) private var criticalAlert = false
    @AppStorage(PaceMilestone.warning.settingKey) private var warningAlert = false
    @AppStorage(PaceMilestone.burningFast.settingKey) private var burningFastAlert = false
    @AppStorage(PaceMilestone.useItOrLoseIt.settingKey) private var useItOrLoseIt = false
    @State private var notificationsDenied = false

    var body: some View {
        @Bindable var dataStore = dataStore

        SettingsPage(title: "Alerts", subtitle: "Decide which limits surface in Priority and which ones notify you.") {
            SettingsGroup("Thresholds") {
                SettingsRow(icon: "exclamationmark.triangle", title: "Warning", subtitle: "When a limit turns into a priority.") {
                    TokenCentralMenuPicker(options: PriorityLimits.warningOptions, selection: $dataStore.priorityLimits.warning) { String(localized: "\($0)% left") }
                }
                SettingsDivider()
                SettingsRow(icon: "exclamationmark.octagon", title: "Critical", subtitle: "When a limit turns critically low.") {
                    TokenCentralMenuPicker(options: PriorityLimits.criticalOptions, selection: $dataStore.priorityLimits.critical) { String(localized: "\($0)% left") }
                }
            }

            SettingsGroup("Notifications") {
                alertRow(icon: "exclamationmark.triangle.fill", title: String(localized: "Warning"), subtitle: "When a limit turns into a priority.", priority: nil, notify: $warningAlert, severity: .warning)
                SettingsDivider()
                alertRow(icon: "exclamationmark.octagon.fill", title: String(localized: "Critical"), subtitle: "When a limit turns critically low.", priority: nil, notify: $criticalAlert, severity: .critical)
                SettingsDivider()
                alertRow(icon: "flame.fill", title: String(localized: "Burning Fast"), subtitle: "Will run out before it resets.", priority: $dataStore.showsBurningFast, notify: $burningFastAlert, severity: .warning)
                SettingsDivider()
                alertRow(icon: "hourglass.tophalf.filled", title: String(localized: "Use It or Lose It"), subtitle: "Over 50% left a day before its reset.", priority: $dataStore.showsUseItOrLoseIt, notify: $useItOrLoseIt, severity: .normal)
            }

            if notificationsDenied {
                NotificationSettingsButton(openURL: openURL)
                    .padding(.horizontal, 22)
            }
        }
        .onAppear {
            if criticalAlert || warningAlert || burningFastAlert || useItOrLoseIt { checkNotificationPermission() }
        }
    }

    /// One alert condition: a switch that lists it in Priority and one that notifies about it.
    /// Warning and Critical always show in Priority, so a nil `priority` draws that switch on and dimmed.
    private func alertRow(
        icon: String, title: String, subtitle: String, priority: Binding<Bool>?, notify: Binding<Bool>, severity: WidgetData.MeterSeverity
    ) -> some View {
        SettingsRow(icon: icon, title: LocalizedStringKey(title), subtitle: LocalizedStringKey(subtitle)) {
            HStack(spacing: 14) {
                VStack(spacing: 2) {
                    Toggle(String(localized: "\(title) in Priority"), isOn: priority ?? .constant(true))
                        .disabled(priority == nil)
                        .labelsHidden()
                        .toggleStyle(.checkbox)
                    Text("Priority")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(TokenCentralSettingsTheme.tertiaryText)
                }
                VStack(spacing: 2) {
                    Toggle(String(localized: "Notify About \(title)"), isOn: notify)
                        .labelsHidden()
                        .toggleStyle(.checkbox)
                        .onChange(of: notify.wrappedValue) { _, enabled in
                            if enabled { checkNotificationPermission() }
                        }
                    Text("Notify")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(TokenCentralSettingsTheme.tertiaryText)
                }
            }
        }
    }

    private func checkNotificationPermission() {
        Task { notificationsDenied = await !notifications.requestAuthorization() }
    }
}

/// The inline warning that notification permission is denied, opening System Settings on click.
struct NotificationSettingsButton: View {
    var openURL: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }

    var body: some View {
        Button {
            openURL(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(Bundle.main.bundleIdentifier!)")!)
        } label: {
            Text("Notifications are off for TokenCentral in System Settings.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.notice)
        }
        .buttonStyle(.plain)
    }
}
