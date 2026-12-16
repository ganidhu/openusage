import AppKit
import SwiftUI
import XCTest
@testable import TokenCentral

@MainActor
final class PopoverFooterTests: QuietWindowTestCase {
    /// The footer's left side is live controls only: the version moved to Settings → About, so the
    /// refresh countdown is the one line left and no version text renders.
    func testTheFooterShowsTheCountdownButNotTheVersion() async throws {
        useAccessibilityTree()
        let defaults = isolatedDefaults()
        let store = AccountStore(defaults: defaults, vault: InMemoryCredentialVault())
        try store.add(kind: .claude, label: "Personal", credential: .apiKey("key"))
        let container = AppContainer.forTesting(accounts: store, defaults: defaults)
        let footer = PopoverFooter(screen: .dashboard)
            .frame(width: PanelMetrics.width)
            .tokenCentralEnvironment(container, updater: UpdaterController())
        let (window, host) = show(footer)
        defer { window.close() }
        func labelled(in view: NSView) -> [String] {
            accessibilityNodes(in: view).compactMap { node in
                node.value(forKey: "accessibilityValue") as? String ?? node.value(forKey: "accessibilityLabel") as? String
            }
        }
        let versionText = "TokenCentral \(AppInfo.version)"
        try await waitUntil { labelled(in: host).contains { $0.hasPrefix("Next update in") } }
        XCTAssertFalse(labelled(in: host).contains(versionText), "the version moved to Settings → About")
    }
}
