import XCTest
@testable import TokenCentral

final class ClaudeDuetTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDuetCreditReadsTheWeeklyPromotionalAllowance() throws {
        let json = #"""
        {"maple_sundial":{"started":false,"listed_only":true,"limit_dollars":500,"used_dollars":124.75,
          "remaining_dollars":375.25,"locked_reason":null,"state":"available",
          "resets_at":"2099-12-12T14:00:00+00:00","ends_at":"2100-01-09T07:59:59+00:00"}}
        """#
        let lines = try ClaudeUsageMapper.mapUsageResponse(.json(json), at: now)
        let reset = try XCTUnwrap(ClaudeUsageMapper.resetDate("2099-12-12T14:00:00+00:00"))
        XCTAssertEqual(lines, [
            .progress(
                label: "Duet Credit",
                used: 124.75,
                limit: 500,
                format: .currency(code: "USD"),
                resetsAt: reset,
                periodDurationMs: MetricPeriod.weekMs
            )
        ])
    }

    func testInactiveInvalidOrExpiredDuetCreditDoesNotDisturbOrdinaryUsage() throws {
        let blocks = [
            "null",
            #"{"started":false,"state":"paused","limit_dollars":500,"remaining_dollars":500,"resets_at":"2099-12-12T14:00:00Z","ends_at":"2100-01-09T07:59:59Z"}"#,
            #"{"started":false,"limit_dollars":500,"remaining_dollars":500,"resets_at":"2099-12-12T14:00:00Z","ends_at":"2100-01-09T07:59:59Z"}"#,
            #"{"started":true,"state":"available","locked_reason":"policy","limit_dollars":500,"remaining_dollars":500,"resets_at":"2099-12-12T14:00:00Z","ends_at":"2100-01-09T07:59:59Z"}"#,
            #"{"started":true,"limit_dollars":500,"remaining_dollars":501,"resets_at":"2099-12-12T14:00:00Z","ends_at":"2100-01-09T07:59:59Z"}"#,
            #"{"started":true,"limit_dollars":500,"remaining_dollars":100,"resets_at":"not-a-date","ends_at":"2100-01-09T07:59:59Z"}"#,
            #"{"started":true,"limit_dollars":500,"remaining_dollars":100,"resets_at":"2000-12-12T14:00:00Z","ends_at":"2100-01-09T07:59:59Z"}"#
        ]
        for block in blocks {
            let json = #"{"five_hour":{"utilization":12},"maple_sundial":\#(block)}"#
            let lines = try ClaudeUsageMapper.mapUsageResponse(.json(json), at: now)
            XCTAssertEqual(lines, [.percent("Session", 12, periodMs: MetricPeriod.sessionMs)], block)
        }
    }

    func testExhaustedDuetCreditStaysVisibleUntilItsReset() throws {
        let json = #"""
        {"maple_sundial":{"started":true,"state":"exhausted","limit_dollars":500,"remaining_dollars":0,
          "resets_at":"2099-12-12T14:00:00+00:00","ends_at":"2100-01-09T07:59:59+00:00"}}
        """#
        let lines = try ClaudeUsageMapper.mapUsageResponse(.json(json), at: now)
        let reset = try XCTUnwrap(ClaudeUsageMapper.resetDate("2099-12-12T14:00:00+00:00"))
        XCTAssertEqual(lines, [
            .progress(
                label: "Duet Credit",
                used: 500,
                limit: 500,
                format: .currency(code: "USD"),
                resetsAt: reset,
                periodDurationMs: MetricPeriod.weekMs
            )
        ])
    }

    @MainActor
    func testAUsageReadPublishesDuetCreditAndTheWeeklyProductBreakdown() async throws {
        let usage = #"""
        {"seven_day":{"utilization":45},"maple_sundial":{"started":false,"state":"available","limit_dollars":500,
          "remaining_dollars":375.25,"resets_at":"2099-12-12T14:00:00+00:00","ends_at":"2100-01-09T07:59:59+00:00"},
         "seven_day_breakdown":{"rows":[
           {"key":"claude_code","display_name":"Claude Code","percent":94},
           {"key":"duet","display_name":"Claude Duet","percent":6}]}}
        """#
        let vault = InMemoryCredentialVault()
        let account = Account(kind: .claude, label: "Work")
        try vault.save(.oauth(OAuthTokens(accessToken: "token-a", refreshToken: "refresh-a")), for: account.id)
        let runtime = AccountProviderRuntime(
            account: account,
            vault: vault,
            http: ClaudeFixtures.anthropic(usage: usage)
        )

        let snapshot = try await runtime.refresh().get()
        XCTAssertEqual(snapshot.line(label: "Duet Credit")?.label, "Duet Credit")
        XCTAssertEqual(snapshot.productBreakdowns?["weekly"]?.products.map(\.name), ["Claude Code", "Claude Duet"])
    }

    func testWeeklyProductBreakdownKeepsDuetWithTheOtherNonzeroShares() throws {
        let json = #"""
        {"seven_day":{"utilization":45},"seven_day_breakdown":{
          "as_of":"2026-11-17T03:04:38+00:00","window_started_at":"2026-11-13T01:00:00+00:00",
          "rows":[
            {"key":"claude_code","display_name":"Claude Code","percent":94},
            {"key":"chat","display_name":"Chats","percent":0},
            {"key":"cowork","display_name":"Cowork","percent":0},
            {"key":"duet","display_name":"Claude Duet","percent":6},
            {"key":"other","display_name":"Other","percent":0}
          ]}}
        """#
        let breakdown = try XCTUnwrap(ClaudeUsageMapper.weeklyProductBreakdown(.json(json)))
        XCTAssertEqual(breakdown.products.map(\.name), ["Claude Code", "Claude Duet"])
        XCTAssertEqual(breakdown.products.map(\.sharePercent), [94, 6])
    }

    func testWeeklyProductBreakdownIsAbsentWithoutTheCombinedWeeklyWindow() throws {
        let json = #"""
        {"seven_day":null,"seven_day_oauth_apps":{"utilization":45},"seven_day_breakdown":{
          "rows":[{"key":"duet","display_name":"Claude Duet","percent":100}]}}
        """#
        XCTAssertNil(try ClaudeUsageMapper.weeklyProductBreakdown(.json(json)))
    }

    func testMalformedWeeklyProductBreakdownIsIgnored() throws {
        let json = #"""
        {"seven_day":{"utilization":45},"seven_day_breakdown":{
          "rows":[{"key":"claude_code","display_name":"Claude Code","percent":60},{"key":"duet","display_name":"Claude Duet","percent":30}]}}
        """#
        XCTAssertNil(try ClaudeUsageMapper.weeklyProductBreakdown(.json(json)))
    }
}
