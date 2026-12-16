import AppKit
import SwiftUI
import XCTest
@testable import TokenCentral

@MainActor
final class DisplaySettingsTests: QuietWindowTestCase {
    /// The settings window's panes group their rows under capsule headings.
    func testGeneralListsItsGroupsInOrder() async throws {
        let (_, window, host) = showPane { SettingsGeneralPane() }
        defer { window.close() }
        try await waitUntil { self.texts(in: host).contains("UPDATES") }
        let groups = texts(in: host).filter { ["STARTUP", "APPEARANCE", "SYNC", "UPDATES"].contains($0) }
        XCTAssertEqual(groups, ["STARTUP", "APPEARANCE", "SYNC", "UPDATES"])
        for row in ["Launch at Login", "Default Tab", "Global Shortcut", "Theme", "Time Format"] {
            XCTAssertTrue(texts(in: host).contains(row), "missing row \(row)")
        }
    }

    func testDisplayListsItsGroupsAndRowsInOrder() async throws {
        let (_, window, host) = showPane { SettingsDisplayPane() }
        defer { window.close() }
        try await waitUntil { self.texts(in: host).contains("UNIFY ACCOUNTS") }
        let groups = texts(in: host).filter { ["USAGE", "MENU BAR", "UNIFY ACCOUNTS"].contains($0) }
        XCTAssertEqual(groups, ["USAGE", "MENU BAR", "UNIFY ACCOUNTS"])
        for row in ["Show Usage As", "Reset Times", "Pace Marks", "Max Accounts Shown", "Show Priority Only", "Claude", "ChatGPT"] {
            XCTAssertTrue(texts(in: host).contains(row), "missing row \(row)")
        }
    }

    /// The shell surfaces what a row does as its subtitle, directly on the row.
    func testRowsCarryTheirExplanationsAsSubtitles() async throws {
        let (_, window, host) = showPane { SettingsDisplayPane() }
        defer { window.close() }
        try await waitUntil { self.texts(in: host).contains("Where usage would be at an even pace.") }
        for explainer in [
            "Where usage would be at an even pace.",
            "Show only limits that need attention based on your set thresholds.",
            "Show usage limits as if all accounts were one.",
        ] {
            XCTAssertTrue(texts(in: host).contains(explainer), "missing subtitle: \(explainer)")
        }
    }

    func testDisplayShowsTheSavedAccountLimitAndPrioritySwitch() async throws {
        let defaults = isolatedDefaults()
        defaults.set("upToTwo", forKey: "menuBarLimit")
        let (container, window, host) = showPane(defaults: defaults) { SettingsDisplayPane() }
        defer { window.close() }
        try await waitUntil { self.texts(in: host).contains("Show Priority Only") }
        XCTAssertFalse(container.layout.menuBarPriorityOnly)
        let toggle = try XCTUnwrap(switchNode(named: "Show Priority Only", in: host))
        toggle.perform(NSSelectorFromString("accessibilityPerformPress"))
        try await waitUntil { container.layout.menuBarPriorityOnly }
        XCTAssertTrue(LayoutStore(registry: container.layout.registry, defaults: defaults).menuBarPriorityOnly)
    }

    func testUnifyAccountsHasASwitchForClaudeAndChatGPTThatIsSaved() async throws {
        let defaults = isolatedDefaults()
        let (container, window, host) = showPane(defaults: defaults) { SettingsDisplayPane() }
        defer { window.close() }
        try await waitUntil { self.switchNode(named: "Claude", in: host) != nil }
        XCTAssertFalse(container.layout.unifiesAccounts(of: .claude))
        XCTAssertFalse(container.layout.unifiesAccounts(of: .codex))

        container.layout.setUnifiesAccounts(true, of: .claude)
        try await waitUntil { self.switchIsOn("Claude", in: host) == true }

        try XCTUnwrap(switchNode(named: "ChatGPT", in: host)).perform(NSSelectorFromString("accessibilityPerformPress"))
        try await waitUntil { container.layout.unifiesAccounts(of: .codex) }
        XCTAssertEqual(LayoutStore(registry: container.layout.registry, defaults: defaults).state.unifiedProviderKinds, [.claude, .codex],
                       "the switch saves one setting")
    }

    func testEachAlertsPriorityAndNotifySwitchDrivesItsOwnSavedSetting() async throws {
        let defaults = isolatedDefaults()
        let (_, window, host) = showPane(defaults: defaults) { SettingsAlertsPane(notifications: AppNotifications(authorizationStatus: { .authorized })) }
        defer { window.close() }
        func switches() -> [String: NSObject] {
            Dictionary(accessibilityNodes(in: host).compactMap { node in
                guard node.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.checkBox.rawValue,
                      let label = node.value(forKey: "accessibilityLabel") as? String else { return nil }
                return (label, node)
            }, uniquingKeysWith: { first, _ in first })
        }
        func isOn(_ label: String) -> Bool? { (switches()[label]?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue }
        func saved() -> [Bool] {
            [defaults.object(forKey: "priorityBurningFast") as? Bool ?? true, defaults.object(forKey: "priorityUseItOrLoseIt") as? Bool ?? true]
                + [PaceMilestone.warning, .critical, .burningFast, .useItOrLoseIt].map { defaults.bool(forKey: $0.settingKey) }
        }
        let alerts = ["Warning", "Critical", "Burning Fast", "Use It or Lose It"]
        try await waitUntil { switches().count == 8 }
        XCTAssertEqual(alerts.map { isOn("\($0) in Priority") }, [true, true, true, true])
        XCTAssertEqual(alerts.map { switches()["\($0) in Priority"]?.value(forKey: "accessibilityEnabled") as? Bool }, [false, false, true, true],
                       "Warning and Critical always show in Priority")
        XCTAssertEqual(alerts.map { isOn("Notify About \($0)") }, [false, false, false, false])
        XCTAssertEqual(saved(), [true, true, false, false, false, false])

        let presses: [(String, [Bool])] = [
            ("Burning Fast in Priority", [false, true, false, false, false, false]),
            ("Use It or Lose It in Priority", [false, false, false, false, false, false]),
            ("Notify About Warning", [false, false, true, false, false, false]),
            ("Notify About Critical", [false, false, true, true, false, false]),
            ("Notify About Burning Fast", [false, false, true, true, true, false]),
            ("Notify About Use It or Lose It", [false, false, true, true, true, true]),
        ]
        for (label, expected) in presses {
            let wasOn = try XCTUnwrap(isOn(label), label)
            try XCTUnwrap(switches()[label], label).perform(NSSelectorFromString("accessibilityPerformPress"))
            try await waitUntil { saved() == expected && isOn(label) == !wasOn }
            XCTAssertEqual(saved(), expected, "\(label) saves only its own setting")
        }
    }

    private func showPane<Content: View>(
        defaults: UserDefaults? = nil, @ViewBuilder pane: () -> Content
    ) -> (AppContainer, NSWindow, NSView) {
        useAccessibilityTree()
        let defaults = defaults ?? isolatedDefaults()
        let container = makeContainer(defaults: defaults)
        let view = pane()
            .defaultAppStorage(defaults)
            .tokenCentralEnvironment(container, updater: UpdaterController())
        let (window, host) = show(view, size: CGSize(width: 700, height: 900))
        return (container, window, host)
    }

    private func switchNode(named label: String, in host: NSView) -> NSObject? {
        accessibilityNodes(in: host).first {
            $0.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.checkBox.rawValue
                && $0.value(forKey: "accessibilityLabel") as? String == label
        }
    }

    private func switchIsOn(_ label: String, in host: NSView) -> Bool? {
        (switchNode(named: label, in: host)?.value(forKey: "accessibilityValue") as? NSNumber)?.boolValue
    }

    /// Skips text fields: walking into the Global Shortcut recorder's search field aborts the test process.
    private func children(of node: NSObject) -> [Any] {
        guard node.value(forKey: "accessibilityRole") as? String != NSAccessibility.Role.textField.rawValue else { return [] }
        return node.value(forKey: "accessibilityChildren") as? [Any] ?? []
    }

    private func texts(in element: Any) -> [String] {
        guard let node = element as? NSObject else { return [] }
        let text = node.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.staticText.rawValue
            ? (node.value(forKey: "accessibilityValue") as? String ?? node.value(forKey: "accessibilityLabel") as? String) : nil
        return [text].compactMap { $0 } + children(of: node).flatMap(texts)
    }
}
