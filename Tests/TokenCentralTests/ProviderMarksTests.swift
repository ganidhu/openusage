import XCTest
@testable import TokenCentral

@MainActor
final class ProviderMarksTests: XCTestCase {
    func testEveryBundledMarkLoadsNativelyAtANonZeroSize() throws {
        let urls = try XCTUnwrap(Bundle.tokenCentralResources.urls(forResourcesWithExtension: "svg", subdirectory: "ProviderIcons"))
        let ids = Set(urls.map { $0.deletingPathExtension().lastPathComponent })
        XCTAssertTrue(ids.isSuperset(of: ProviderKind.allCases.map(\.rawValue) + ["tokencentral", CLIProxyHub.markID]), "\(ids.sorted())")
        for id in ids.sorted() {
            let mark = try XCTUnwrap(ProviderMarks.mark(for: id), "\(id) should load")
            XCTAssertGreaterThan(mark.bounds.width, 0, id)
            XCTAssertGreaterThan(mark.bounds.height, 0, id)
        }
    }
}
