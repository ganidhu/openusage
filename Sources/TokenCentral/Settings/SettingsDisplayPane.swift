import SwiftUI

struct SettingsDisplayPane: View {
    @Environment(WidgetDataStore.self) private var dataStore
    @Environment(LayoutStore.self) private var layout

    var body: some View {
        @Bindable var dataStore = dataStore
        @Bindable var layout = layout

        SettingsPage(title: "Display", subtitle: "Choose how usage reads in the dashboard and the menu bar.") {
            SettingsGroup("Usage") {
                SettingsRow(icon: "chart.bar", title: "Show Usage As") {
                    TokenCentralMenuPicker(options: WidgetDisplayMode.allCases, selection: $dataStore.meterStyle) { $0.label }
                }
                SettingsDivider()
                SettingsRow(icon: "arrow.counterclockwise", title: "Reset Times") {
                    TokenCentralMenuPicker(options: ResetDisplayMode.allCases, selection: $dataStore.resetDisplayMode) { $0.label }
                }
                SettingsDivider()
                SettingsRow(icon: "ruler", title: "Pace Marks", subtitle: "Where usage would be at an even pace.") {
                    Toggle("Pace Marks", isOn: $dataStore.showsPaceMarks)
                        .labelsHidden()
                }
                SettingsDivider()
                SettingsRow(icon: "chart.pie", title: "Total Spend Card", subtitle: "Cross-provider totals at the top of All Usage.") {
                    Toggle("Total Spend Card", isOn: $dataStore.showsTotalSpend)
                        .labelsHidden()
                }
            }

            SettingsGroup("Menu Bar") {
                SettingsRow(icon: "menubar.rectangle", title: "Style", subtitle: "Accounts shows badged columns; Classic and Bars bring back the original strip.") {
                    TokenCentralMenuPicker(options: MenuBarStyle.allCases, selection: $dataStore.menuBarStyle) { $0.label }
                }
                SettingsDivider()
                SettingsRow(icon: "menubar.rectangle", title: "Max Accounts Shown") {
                    TokenCentralMenuPicker(options: MenuBarLimit.allCases, selection: $layout.menuBarLimit) { $0.label }
                }
                SettingsDivider()
                SettingsRow(icon: "exclamationmark.triangle", title: "Show Priority Only", subtitle: "Show only limits that need attention based on your set thresholds.") {
                    Toggle("Show Priority Only", isOn: $layout.menuBarPriorityOnly)
                        .labelsHidden()
                }
            }

            SettingsGroup("Unify Accounts") {
                ForEach(Array(ProviderKind.unifiable.enumerated()), id: \.element) { index, kind in
                    if index > 0 { SettingsDivider() }
                    SettingsRow(icon: "person.2", title: LocalizedStringKey(kind.displayName), subtitle: index == 0 ? "Show usage limits as if all accounts were one." : nil) {
                        Toggle(kind.displayName, isOn: Binding(
                            get: { layout.unifiesAccounts(of: kind) },
                            set: { unifies in withAnimation(Motion.spring) { _ = layout.setUnifiesAccounts(unifies, of: kind) } }
                        ))
                        .labelsHidden()
                    }
                }
            }
        }
    }
}
