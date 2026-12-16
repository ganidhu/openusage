import Foundation
import XCTest
@testable import TokenCentral

@MainActor
final class OpenCodeProviderTests: XCTestCase {
    private static let signIn = AccountCredential.oauth(OAuthTokens(accessToken: "console", extras: [OpenCodeLogin.orgKey: "wrk_01"]))
    private nonisolated static let usageExport = """
    day,user_type,user_id,user_name,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_micro_cents,cost_usd
    2026-11-24,service_account,svcacct_1,CI Pipeline,opencode-go,muse-spark,2,100,20,30,4,6,125000000,1.25
    2026-11-24,member,user_1,ada@example.com,opencode-go,muse-spark,1,50,10,20,2,3,25000000,0.25
    2026-11-24,member,user_1,ada@example.com,opencode-go,deepseek-flash,2,150,30,40,4,2,50000000,0.50
    2026-11-23,member,user_1,ada@example.com,opencode-go,muse-spark,4,200,40,60,8,12,300000000,3.00
    """

    private func runtime(
        _ credential: AccountCredential,
        now: @escaping () -> Date = Date.init,
        handler: @escaping @Sendable (HTTPRequest) async throws -> HTTPResponse
    ) throws -> (AccountProviderRuntime, RoutingHTTPClient) {
        let http = RoutingHTTPClient(handler: handler)
        return (try AccountProviderRuntime.forTesting(.opencodeGo, label: "OpenCode", credential: credential, http: http, now: now), http)
    }

    func testAccountSavedUnderTheOldRawValueStillLoads() throws {
        let defaults = isolatedDefaults()
        let saved = #"[{"id":"8AD3B217-0000-4000-8000-000000000000","kind":"opencode","label":"Work","addedAt":0}]"#
        defaults.set(Data(saved.utf8), forKey: AccountStore.storageKey)

        let account = try XCTUnwrap(AccountStore(defaults: defaults, vault: InMemoryCredentialVault()).accounts.first)

        XCTAssertEqual(account.kind, .opencodeGo)
        XCTAssertEqual(account.label, "Work")
        XCTAssertEqual(account.cardID, "opencode@8ad3b217")
        XCTAssertEqual(account.kind.displayName, "OpenCode")
    }

    func testAnAPIKeyAccountShowsItsUsageAndNoPlan() async throws {
        let (runtime, http) = try runtime(.apiKey("key")) { _ in .json(ProviderFixtures.openCodeUsage) }

        let snapshot = try await runtime.refresh().get()

        XCTAssertEqual(snapshot.displayName, "OpenCode")
        XCTAssertNil(snapshot.plan)
        XCTAssertEqual(snapshot.lines.map(\.label), ["Session", "Weekly", "Monthly"])
        XCTAssertEqual(runtime.widgetDescriptors.map(\.id).first, "\(runtime.account.cardID).session")
        XCTAssertEqual(http.requests.map(\.url.path), [OpenCodeUsageClient.usageURL.path, OpenCodeUsageClient.usageExportURL.path])
    }

    func testASignedInAccountShowsThePlanGoStatusNames() async throws {
        let (runtime, http) = try runtime(Self.signIn) { request in
            request.url == OpenCodeUsageClient.goStatusURL ? .json(#"{"product":"go-plus","access":{}}"#) : .json(ProviderFixtures.openCodeUsage)
        }

        let snapshot = try await runtime.refresh().get()

        XCTAssertEqual(snapshot.plan, "Go Plus")
        XCTAssertEqual(snapshot.lines.map(\.label), ["Session", "Weekly", "Monthly"])
        XCTAssertEqual(Set(http.requests.map(\.url.path)), [OpenCodeUsageClient.usageURL.path, OpenCodeUsageClient.goStatusURL.path, OpenCodeUsageClient.usageExportURL.path])
        XCTAssertEqual(Set(http.requests.map { $0.headers["Authorization"] }), ["Bearer console"])
        XCTAssertEqual(http.requests.first { $0.url == OpenCodeUsageClient.usageURL }?.headers["x-opencode-org-id"], "wrk_01")
        XCTAssertEqual(http.requests.first { $0.url == OpenCodeUsageClient.goStatusURL }?.headers["x-org-id"], "wrk_01")
    }

    func testAFailedPlanReadKeepsTheUsageAndDropsThePlan() async throws {
        let clock = TestClock(Date(timeIntervalSince1970: 1_800_000_000))
        let planReads = TestSwitch(0)
        let (runtime, _) = try runtime(Self.signIn, now: { clock.now }) { request in
            guard request.url == OpenCodeUsageClient.goStatusURL else { return .json(ProviderFixtures.openCodeUsage) }
            return planReads.value == 0 ? .json(#"{"product":"go"}"#) : .json("{}", status: 500)
        }
        let first = try await runtime.refresh().get()
        XCTAssertEqual(first.plan, "Go")

        planReads.value = 1
        clock.set(clock.now.addingTimeInterval(RefreshSetting.secondaryReadInterval))
        let snapshot = try await runtime.refresh().get()

        XCTAssertNil(snapshot.plan)
        XCTAssertEqual(snapshot.lines.map(\.label), ["Session", "Weekly", "Monthly"])
    }

    func testAnAPIKeyWithUsageReadShowsCostTokenAndModelHistory() async throws {
        let now = try XCTUnwrap(TokenCentralISO8601.date(from: "2026-11-24T12:00:00Z"))
        let (runtime, http) = try runtime(.apiKey("key"), now: { now }) { request in
            switch request.url.path {
            case OpenCodeUsageClient.usageURL.path: return .json(ProviderFixtures.openCodeUsage)
            case OpenCodeUsageClient.usageExportURL.path: return .json(Self.usageExport)
            default: return .status(404)
            }
        }

        let snapshot = try await runtime.refresh().get()

        XCTAssertEqual(snapshot.lines.map(\.label), ["Session", "Weekly", "Monthly", "Today", "Yesterday", "Last 30 Days"])
        XCTAssertEqual(snapshot.lines[3], .values(label: "Today", values: [
            MetricValue(number: 2, kind: .dollars), MetricValue(number: 471, kind: .count, englishLabel: "tokens")
        ]))
        XCTAssertEqual(snapshot.lines[4], .values(label: "Yesterday", values: [
            MetricValue(number: 3, kind: .dollars), MetricValue(number: 320, kind: .count, englishLabel: "tokens")
        ]))
        XCTAssertEqual(snapshot.lines[5], .values(label: "Last 30 Days", values: [
            MetricValue(number: 5, kind: .dollars), MetricValue(number: 791, kind: .count, englishLabel: "tokens")
        ]))
        let today = try XCTUnwrap(snapshot.usageBreakdowns?["today"])
        XCTAssertEqual(today.models.map(\.name), ["muse-spark", "deepseek-flash"])
        XCTAssertEqual(today.models.map(\.dollars), [1.5, 0.5])
        let export = try XCTUnwrap(http.requests.first { $0.url.path == OpenCodeUsageClient.usageExportURL.path })
        XCTAssertNil(export.headers["x-org-id"])
        XCTAssertEqual(URLComponents(url: export.url, resolvingAgainstBaseURL: false)?.queryItems, [URLQueryItem(name: "range", value: "30d")])
    }

    func testASignedInAccountReadsTheExportInItsWorkspace() async throws {
        let now = try XCTUnwrap(TokenCentralISO8601.date(from: "2026-11-24T12:00:00Z"))
        let (runtime, http) = try runtime(Self.signIn, now: { now }) { request in
            switch request.url.path {
            case OpenCodeUsageClient.usageURL.path: return .json(ProviderFixtures.openCodeUsage)
            case OpenCodeUsageClient.usageExportURL.path: return .json(Self.usageExport)
            case OpenCodeUsageClient.goStatusURL.path: return .json(#"{"product":"go"}"#)
            default: return .status(404)
            }
        }

        _ = try await runtime.refresh().get()

        let export = try XCTUnwrap(http.requests.first { $0.url.path == OpenCodeUsageClient.usageExportURL.path })
        XCTAssertEqual(export.headers["Authorization"], "Bearer console")
        XCTAssertEqual(export.headers["x-org-id"], "wrk_01")
    }

    func testAnEmptyUsageExportStillReadsItsRangesAsZero() async throws {
        let now = try XCTUnwrap(TokenCentralISO8601.date(from: "2026-11-24T12:00:00Z"))
        let (runtime, _) = try runtime(.apiKey("key"), now: { now }) { request in
            switch request.url.path {
            case OpenCodeUsageClient.usageURL.path: return .json(ProviderFixtures.openCodeUsage)
            case OpenCodeUsageClient.usageExportURL.path:
                return .json("day,user_type,user_id,user_name,provider,model,requests,input_tokens,output_tokens,cache_read_tokens,cache_write_5m_tokens,cache_write_1h_tokens,cost_micro_cents,cost_usd\r\n")
            default: return .status(404)
            }
        }

        let snapshot = try await runtime.refresh().get()

        XCTAssertEqual(snapshot.lines.map(\.label), ["Session", "Weekly", "Monthly", "Today", "Yesterday", "Last 30 Days"])
        XCTAssertEqual(snapshot.lines[3], .values(label: "Today", values: [
            MetricValue(number: 0, kind: .dollars), MetricValue(number: 0, kind: .count, englishLabel: "tokens")
        ]))
    }

    func testAKeyWithoutUsageReadKeepsItsCapsAndHidesHistory() async throws {
        let (runtime, _) = try runtime(.apiKey("key")) { request in
            switch request.url.path {
            case OpenCodeUsageClient.usageURL.path: return .json(ProviderFixtures.openCodeUsage)
            case OpenCodeUsageClient.usageExportURL.path:
                return .json(#"{"error":{"code":"missing_scope","message":"missing usage:read"}}"#, status: 403)
            default: return .status(404)
            }
        }
        let store = WidgetDataStore.forTesting([runtime], defaults: isolatedDefaults())

        await store.refreshAll()

        for key in ["session", "weekly", "monthly"] {
            let descriptor = try XCTUnwrap(runtime.widgetDescriptors.first { $0.key == key })
            XCTAssertTrue(store.data(for: descriptor).hasData, key)
        }
        for key in ["today", "yesterday", "last30"] {
            let descriptor = try XCTUnwrap(runtime.widgetDescriptors.first { $0.key == key })
            XCTAssertFalse(store.data(for: descriptor).hasData, key)
        }
    }

    func testAnAPIKeyAccountCanRotateItsKeyThenSignInAsTheSameAccount() async throws {
        let defaults = isolatedDefaults()
        let vault = InMemoryCredentialVault()
        let accounts = AccountStore(defaults: defaults, vault: vault)
        let account = try accounts.add(kind: .opencodeGo, label: "Work", credential: .apiKey("key"))
        _ = try accounts.add(kind: .opencodeGo, label: "Personal", credential: .apiKey("other-key"))
        let http = RoutingHTTPClient { request in
            if request.headers["Authorization"] == "Bearer invalid" { return .status(401) }
            return request.url == OpenCodeUsageClient.goStatusURL ? .json(#"{"product":"go"}"#) : .json(ProviderFixtures.openCodeUsage)
        }
        let container = AppContainer.forTesting(accounts: accounts, defaults: defaults, http: http)
        let session = "\(account.cardID).session"
        let cards = container.dataStore.accounts(in: container.layout.displayGroups)
        XCTAssertTrue(container.layout.setMenuBar([session], shown: true, in: cards))
        let order = accounts.accounts.map(\.id)
        let signedInWithKey = await container.signsInWithKey(account.cardID)
        XCTAssertTrue(signedInWithKey)
        do {
            try await container.replaceKey("invalid", for: account.cardID)
            XCTFail("A refused key was accepted")
        } catch {
            XCTAssertEqual(error.localizedDescription, "OpenCode rejected the API key.")
        }
        XCTAssertEqual(try vault.load(account.id), .apiKey("key"))
        try await container.replaceKey(" new-key ", for: account.cardID)
        XCTAssertEqual(try vault.load(account.id), .apiKey("new-key"))
        XCTAssertEqual(accounts.accounts.map(\.id), order)
        XCTAssertEqual(container.layout.state.menuBarSelections[account.cardID], [session])
        XCTAssertNil(container.dataStore.snapshots[account.cardID]?.plan)

        let signIn = AccountCredential.oauth(.init(accessToken: "console", extras: [OAuthTokens.identityKey: "opencode:usr_01:wrk_01", OpenCodeLogin.orgKey: "wrk_01"]))

        try await container.replaceCredential(signIn, for: account.cardID)

        XCTAssertEqual(try vault.load(account.id), signIn)
        XCTAssertEqual(accounts.accounts.map(\.id), order)
        XCTAssertEqual(accounts.account(cardID: account.cardID)?.label, "Work")
        XCTAssertEqual(container.layout.state.menuBarSelections[account.cardID], [session])
        let stillOnKey = await container.signsInWithKey(account.cardID)
        XCTAssertFalse(stillOnKey)
    }
}
