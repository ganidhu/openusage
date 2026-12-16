import XCTest
@testable import TokenCentral

final class CapyUsageTests: XCTestCase {
    private static let balanceBody = #"{"currency":"USD","remainingDollars":1840.5,"unlimited":false,"periodStart":"2026-10-03T00:00:00.000Z","periodEnd":"2026-11-03T00:00:00.000Z"}"#
    private static let unlimitedBody = #"{"currency":"USD","remainingDollars":null,"unlimited":true,"periodStart":null,"periodEnd":null}"#

    private static func seriesBody(items: String) -> String {
        #"{"currency":"USD","from":"2026-11-01T00:00:00Z","to":"2026-12-01T00:00:00Z","granularity":"day","groupBy":["item"],"items":[\#(items)],"cursor":null}"#
    }

    private static func llmRow(day: String, model: String, billed: Double, input: Int, output: Int) -> String {
        #"{"start":"\#(day)T00:00:00Z","end":"\#(day)T23:59:59Z","dimensions":{"itemType":"llm","itemId":"\#(model)","model":"\#(model)","label":"\#(model)"},"llmDollars":\#(billed),"imageDollars":0,"vmDollars":0,"standaloneTokenFeeDollars":0,"billedDollars":\#(billed),"referenceDollars":{"connectedSubscription":0,"byok":0},"tokens":{"inputTokens":\#(input),"outputTokens":\#(output),"cacheReadTokens":0,"cacheWriteTokens":0}}"#
    }

    func testTheBalanceLineCarriesRemainingCredit() throws {
        let lines = CapyUsageMapper.balanceLines(Data(Self.balanceBody.utf8))
        guard case .values(let label, let values, _) = try XCTUnwrap(lines.first) else {
            return XCTFail("expected a values line")
        }
        XCTAssertEqual(label, "Credit Balance")
        XCTAssertEqual(values.first?.number, 1840.5)
        XCTAssertEqual(values.first?.kind, .dollars)
    }

    func testAnUnlimitedBalanceReadsAsABadge() {
        let lines = CapyUsageMapper.balanceLines(Data(Self.unlimitedBody.utf8))
        guard case .badge(let label, let text) = lines.first else {
            return XCTFail("expected a badge line")
        }
        XCTAssertEqual(label, "Credit Balance")
        XCTAssertEqual(text, "Unlimited")
    }

    func testAProjectScopedKeySilentlyHasNoBalanceLine() {
        XCTAssertTrue(CapyUsageMapper.balanceLines(Data(#"{"error":"forbidden"}"#.utf8)).isEmpty)
    }

    func testSeriesRowsAggregateIntoDaysWithModelSplits() throws {
        let body = Self.seriesBody(items: [
            Self.llmRow(day: "2026-11-30", model: "gpt-5.5", billed: 2.0, input: 1000, output: 200),
            Self.llmRow(day: "2026-11-30", model: "claude-opus-4.6", billed: 3.5, input: 2000, output: 400),
            #"{"start":"2026-11-30T00:00:00Z","end":"2026-11-30T23:59:59Z","dimensions":{"itemType":"vm","itemId":"vm","model":"","label":"Cloud machine"},"llmDollars":0,"imageDollars":0,"vmDollars":1.25,"standaloneTokenFeeDollars":0,"billedDollars":1.25,"referenceDollars":{"connectedSubscription":0,"byok":0},"tokens":{"inputTokens":0,"outputTokens":0,"cacheReadTokens":0,"cacheWriteTokens":0}}"#,
        ].joined(separator: ","))
        let days = try XCTUnwrap(CapyHistorySource.days(Data(body.utf8), calendar: .utc))
        let dayStart = Date(timeIntervalSince1970: 1_795_996_800) // 2026-11-30 UTC
        let day = try XCTUnwrap(days[dayStart])
        XCTAssertEqual(day.totals[.spend], 6.75)
        XCTAssertEqual(day.totals[.tokens], 3600)
        XCTAssertEqual(day.byModel?["gpt-5.5"]?[.spend], 2.0)
        XCTAssertEqual(day.byModel?["claude-opus-4.6"]?[.tokens], 2400)
        XCTAssertNil(day.byModel?["Cloud machine"], "machine time is not a model")
    }

    func testAnEmptySeriesReadsAsNoDays() throws {
        let days = try XCTUnwrap(CapyHistorySource.days(Data(Self.seriesBody(items: "").utf8), calendar: .utc))
        XCTAssertTrue(days.isEmpty)
    }

    func testAMalformedRowRejectsTheWholeRead() {
        let body = Self.seriesBody(items: #"{"start":"not-a-date"}"#)
        XCTAssertNil(CapyHistorySource.days(Data(body.utf8), calendar: .utc))
    }

    func testTheSeriesRequestMergesCursorPages() async throws {
        let first = #"{"currency":"USD","granularity":"day","items":[\#(Self.llmRow(day: "2026-11-29", model: "gpt-5.5", billed: 1.0, input: 10, output: 5))],"cursor":"123:abc"}"#
        let second = #"{"currency":"USD","granularity":"day","items":[\#(Self.llmRow(day: "2026-11-30", model: "gpt-5.5", billed: 2.0, input: 20, output: 10))],"cursor":null}"#
        let http = RoutingHTTPClient { request in
            .json(request.url.query?.contains("cursor=") == true ? second : first)
        }
        let response = try await CapyUsageClient(http: http).fetchUsageSeries(apiKey: "key", from: "2026-11-01T00:00:00Z", to: "2026-12-01T00:00:00Z")
        let days = try XCTUnwrap(CapyHistorySource.days(response.body, calendar: .utc))
        XCTAssertEqual(days.count, 2)
    }

    func testAFailedLaterPageFailsTheWholeRead() async throws {
        let first = #"{"currency":"USD","granularity":"day","items":[\#(Self.llmRow(day: "2026-11-29", model: "gpt-5.5", billed: 1.0, input: 10, output: 5))],"cursor":"123:abc"}"#
        let http = RoutingHTTPClient { request in
            if request.url.query?.contains("cursor=") == true { return .status(500) }
            return .json(first)
        }
        let response = try await CapyUsageClient(http: http).fetchUsageSeries(apiKey: "key", from: "2026-11-01T00:00:00Z", to: "2026-12-01T00:00:00Z")
        XCTAssertFalse(response.isSuccess, "a partial series must never pass for a complete one")
    }

    func testMorePagesThanTheCapFailsTheRead() async throws {
        let page = #"{"currency":"USD","granularity":"day","items":[\#(Self.llmRow(day: "2026-11-29", model: "gpt-5.5", billed: 1.0, input: 10, output: 5))],"cursor":"123:abc"}"#
        let http = RoutingHTTPClient { _ in .json(page) }
        do {
            _ = try await CapyUsageClient(http: http).fetchUsageSeries(apiKey: "key", from: "2026-11-01T00:00:00Z", to: "2026-12-01T00:00:00Z")
            XCTFail("an incomplete series must fail the read")
        } catch {}
    }

    @MainActor
    func testAProjectScopedKeyRefreshesWithoutTheBalanceLine() async throws {
        let http = RoutingHTTPClient { request in
            if request.url.path.hasSuffix("/api/v1/usage/balance") { return .status(403) }
            return .json(Self.seriesBody(items: Self.llmRow(day: "2026-11-30", model: "gpt-5.5", billed: 2.0, input: 20, output: 10)))
        }
        let runtime = Self.makeRuntime(http: http)
        let snapshot = try await runtime.refresh().get()
        XCTAssertNil(snapshot.line(label: "Credit Balance"), "a 403 balance means no balance line, not a failure")
        XCTAssertNotNil(snapshot.line(label: "Last 30 Days"), "usage history still shows")
    }

    @MainActor
    func testAKeyThatReadsNeitherBalanceNorSeriesFailsTheRefresh() async throws {
        for seriesStatus in [401, 403, 500] {
            let http = RoutingHTTPClient { request in
                if request.url.path.hasSuffix("/api/v1/usage/balance") { return .status(403) }
                return .status(seriesStatus)
            }
            let runtime = Self.makeRuntime(http: http)
            switch await runtime.refresh() {
            case .success: XCTFail("series \(seriesStatus): an unverifiable key must not pass for a working one")
            case .failure: break
            }
        }
    }

    @MainActor
    func testARateLimitedProbeHoldsInsteadOfFailing() async throws {
        let http = RoutingHTTPClient { request in
            if request.url.path.hasSuffix("/api/v1/usage/balance") { return .status(403) }
            return .status(429)
        }
        let runtime = Self.makeRuntime(http: http)
        _ = try await runtime.refresh().get()
        _ = try await runtime.refresh().get()
        let seriesReads = http.requests.count { $0.url.path.hasSuffix("/api/v1/usage/series") }
        XCTAssertEqual(seriesReads, 1, "the probe re-arms the cooldown instead of knocking again")
    }

    @MainActor
    func testARateLimitedProbeFailsANewSignIn() async throws {
        let http = RoutingHTTPClient { request in
            if request.url.path.hasSuffix("/api/v1/usage/balance") { return .status(403) }
            return .status(429)
        }
        let runtime = Self.makeRuntime(http: http)
        runtime.isCheckingNewSignIn = true
        switch await runtime.refresh() {
        case .success: XCTFail("a 429 vouches for nothing; a sign-in check must not pass unverified")
        case .failure: break
        }
    }

    @MainActor
    func testADeadKeyStillFailsTheRefresh() async throws {
        let http = RoutingHTTPClient { _ in .status(401) }
        let runtime = Self.makeRuntime(http: http)
        switch await runtime.refresh() {
        case .success: XCTFail("a 401 balance is a dead key")
        case .failure: break
        }
    }

    @MainActor
    private static func makeRuntime(http: RoutingHTTPClient) -> AccountProviderRuntime {
        let account = Account(kind: .capy, label: "Work")
        let vault = InMemoryCredentialVault()
        try? vault.save(.apiKey("key"), for: account.id)
        return AccountProviderRuntime(account: account, vault: vault, http: http)
    }
}
