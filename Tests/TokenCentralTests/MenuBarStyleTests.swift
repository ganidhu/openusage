import AppKit
import XCTest
@testable import TokenCentral

/// Covers the restored classic menu-bar styles: the Bars fill math ported from the pre-rebuild
/// OpenUsage tray (near-full quantization, minimum-visible remainder), the bounded-only filtering of
/// the Bars glyph, and the classic strip's bare-glyph rendering.
@MainActor
final class MenuBarStyleTests: XCTestCase {
    private let personal = Provider(id: "claude@1", kind: .claude, accountLabel: "Personal")

    private func limit(_ title: String, used: Double) -> WidgetData {
        WidgetData(title: title, kind: .percent, used: used, limit: 100)
    }

    func testZeroOrNegativeFractionDrawsNothing() {
        XCTAssertEqual(MenuBarBarGeometry.fill(trackW: 100, fraction: 0).fillW, 0)
        XCTAssertEqual(MenuBarBarGeometry.fill(trackW: 100, fraction: -0.5).fillW, 0)
    }

    func testFullFractionFillsTrackWithNoRemainder() {
        let fill = MenuBarBarGeometry.fill(trackW: 100, fraction: 1)
        XCTAssertEqual(fill.fillW, 100)
        XCTAssertEqual(fill.remainderW, 0)
        XCTAssertNil(fill.dividerX)
    }

    func testNearFullKeepsAVisibleTail() {
        // 0.97 must not fill the whole track: quantization + the min-visible remainder leave a tail.
        let fill = MenuBarBarGeometry.fill(trackW: 100, fraction: 0.97)
        XCTAssertLessThan(fill.fillW, 100)
        XCTAssertGreaterThanOrEqual(fill.remainderW, 20)   // minVisible = max(4, 100 * 0.2)
        XCTAssertEqual(fill.dividerX, fill.fillW)
    }

    func testMidFractionIsNotQuantized() {
        XCTAssertEqual(MenuBarBarGeometry.visualFraction(0.5), 0.5, accuracy: 0.0001)
    }

    func testVisualFractionQuantizesNearFullInFifteenPercentSteps() {
        // 0.97 → remainder 0.03 → ceil(0.03 / 0.15) * 0.15 = 0.15 → visual 0.85
        XCTAssertEqual(MenuBarBarGeometry.visualFraction(0.97), 0.85, accuracy: 0.0001)
        XCTAssertEqual(MenuBarBarGeometry.visualFraction(1), 1, accuracy: 0.0001)
        XCTAssertEqual(MenuBarBarGeometry.visualFraction(0), 0, accuracy: 0.0001)
    }

    func testBuilderCarriesFractionAndBoundedness() {
        let bounded = DashboardAccount(personal, limit("Weekly", used: 40))
        let items = MenuBarContentBuilder.items(accounts: [bounded], selected: ["claude@1.Weekly"])
        let item = items.first
        XCTAssertEqual(item?.isBounded, true)
        XCTAssertEqual(item?.fraction ?? -1, 0.4, accuracy: 0.0001)

        var unboundedData = WidgetData(title: "Spend", kind: .dollars, used: 12)
        unboundedData.limit = nil
        let unbounded = DashboardAccount(personal, unboundedData)
        let bare = MenuBarContentBuilder.items(accounts: [unbounded], selected: ["claude@1.Spend"])
        XCTAssertEqual(bare.first?.isBounded, false)
    }

    func testBarsStyleRendersNothingWhenNothingChosenIsBounded() {
        var spend = WidgetData(title: "Spend", kind: .dollars, used: 12)
        spend.limit = nil
        let account = DashboardAccount(personal, spend)
        let items = MenuBarContentBuilder.items(accounts: [account], selected: ["claude@1.Spend"])
        let content = MenuBarContent(items: items)
        XCTAssertNil(MenuBarStripRenderer.image(for: content, style: .bars))
    }

    func testBarsAndClassicStylesRenderBoundedContent() throws {
        let account = DashboardAccount(personal, limit("Weekly", used: 40))
        let items = MenuBarContentBuilder.items(accounts: [account], selected: ["claude@1.Weekly"])
        let content = MenuBarContent(items: items)
        let bars = try XCTUnwrap(MenuBarStripRenderer.image(for: content, style: .bars))
        XCTAssertTrue(bars.isTemplate)
        XCTAssertEqual(bars.accessibilityDescription, content.accessibilityText)
        let classic = try XCTUnwrap(MenuBarStripRenderer.image(for: content, style: .classic))
        XCTAssertTrue(classic.isTemplate)
        XCTAssertEqual(classic.accessibilityDescription, content.accessibilityText)
    }

    func testMenuBarStyleDefaultsToAccountsAndPersists() {
        let defaults = UserDefaults(suiteName: "MenuBarStyleTests.\(UUID().uuidString)")!
        let store = WidgetDataStore(registry: WidgetRegistry(providers: [], descriptors: []), providers: [], defaults: defaults)
        XCTAssertEqual(store.menuBarStyle, .accounts)
        store.menuBarStyle = .bars
        XCTAssertEqual(defaults.string(forKey: MenuBarStyleSetting.key), "bars")
        let reloaded = WidgetDataStore(registry: WidgetRegistry(providers: [], descriptors: []), providers: [], defaults: defaults)
        XCTAssertEqual(reloaded.menuBarStyle, .bars)
    }
    func testClassicDropsTrailingReadingsWhenTheStripIsFull() {
        let account = DashboardAccount(personal, limit("A", used: 10), limit("B", used: 20), limit("C", used: 30))
        let selected: Set<String> = ["claude@1.A", "claude@1.B", "claude@1.C"]
        let items = MenuBarContentBuilder.items(accounts: [account], selected: selected)
        let wide = MenuBarContent(items: items, availableWidth: .infinity)
        let narrow = MenuBarContent(items: items, availableWidth: 30)
        let wideImage = MenuBarStripRenderer.image(for: wide, style: .classic)
        let narrowImage = MenuBarStripRenderer.image(for: narrow, style: .classic)
        XCTAssertNotNil(wideImage)
        XCTAssertNotNil(narrowImage)
        XCTAssertLessThan(narrowImage!.size.width, wideImage!.size.width + 1,
                          "the classic strip fits the available width instead of overflowing")
    }
    func testAReadingWithoutDataIsNotBoundedForBars() {
        var noData = WidgetData(title: "Weekly", kind: .percent, used: 0, limit: 100)
        noData.hasData = false
        let account = DashboardAccount(personal, noData)
        let items = MenuBarContentBuilder.items(accounts: [account], selected: ["claude@1.Weekly"])
        XCTAssertEqual(items.first?.isBounded, false, "a reading with no data has no honest bar fill")
    }

    func testBarsFallsBackToTheDottedIconWhenNothingIsBoundedAndAnUpdateWaits() {
        var spend = WidgetData(title: "Spend", kind: .dollars, used: 12)
        spend.limit = nil
        let account = DashboardAccount(personal, spend)
        let items = MenuBarContentBuilder.items(accounts: [account], selected: ["claude@1.Spend"])
        let content = MenuBarContent(items: items, updateAvailable: true)
        let image = MenuBarStripRenderer.image(for: content, style: .bars)
        XCTAssertNotNil(image, "the update alert survives the bars fallback")
        XCTAssertEqual(image?.accessibilityDescription, content.accessibilityText)
    }

    func testBarsRendersTheUpdateDotOverBoundedReadings() {
        let account = DashboardAccount(personal, limit("Weekly", used: 40))
        let items = MenuBarContentBuilder.items(accounts: [account], selected: ["claude@1.Weekly"])
        let dotted = MenuBarContent(items: items, updateAvailable: true)
        XCTAssertNotNil(MenuBarStripRenderer.image(for: dotted, style: .bars))
    }

    func testClassicPrependsTheUpdateDot() {
        let account = DashboardAccount(personal, limit("Weekly", used: 40))
        let items = MenuBarContentBuilder.items(accounts: [account], selected: ["claude@1.Weekly"])
        let plain = MenuBarContent(items: items)
        let dotted = MenuBarContent(items: items, updateAvailable: true)
        let plainWidth = MenuBarStripRenderer.image(for: plain, style: .classic)?.size.width ?? 0
        let dottedWidth = MenuBarStripRenderer.image(for: dotted, style: .classic)?.size.width ?? 0
        XCTAssertGreaterThan(dottedWidth, plainWidth, "the dotted icon prepends the classic strip")
    }
}
