import Foundation
import XCTest
@testable import TokenCentral

final class UsageSyncTests: XCTestCase {
    private func snapshot(history: UsageHistory? = nil) -> ProviderSnapshot {
        var snapshot = ProviderSnapshot(
            providerID: "acct-1",
            displayName: "Claude · personal",
            plan: "Max",
            lines: [
                .progress(label: "Session", used: 25, limit: 100, format: .percent),
                .values(label: "Today", values: [
                    MetricValue(number: 1.5, kind: .dollars),
                    MetricValue(number: 471, kind: .count, englishLabel: "tokens")
                ]),
                .badge(label: "Extra Usage", text: "Off")
            ],
            refreshedAt: Date(timeIntervalSince1970: 1_781_000_000)
        )
        snapshot.usageHistory = history
        return snapshot
    }

    private func payloadObjects(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testThePushPayloadCarriesLinesInTheWireShape() throws {
        let data = try UsageSyncWireFormat.payload(
            deviceID: "device-1", deviceName: "MacBook", appVersion: "1.0",
            snapshots: [(accountKey: "claude:acct-1", providerKind: "claude", snapshot: snapshot())]
        )

        let payload = try payloadObjects(data)
        let device = try XCTUnwrap(payload["device"] as? [String: Any])
        XCTAssertEqual(device["deviceId"] as? String, "device-1")
        XCTAssertEqual(device["name"] as? String, "MacBook")

        let accounts = try XCTUnwrap(payload["accounts"] as? [[String: Any]])
        XCTAssertEqual(accounts.count, 1)
        let account = accounts[0]
        XCTAssertEqual(account["key"] as? String, "claude:acct-1")
        XCTAssertEqual(account["providerKind"] as? String, "claude")
        XCTAssertEqual(account["displayName"] as? String, "Claude · personal")
        XCTAssertEqual(account["plan"] as? String, "Max")

        let lines = try XCTUnwrap(account["lines"] as? [[String: Any]])
        XCTAssertEqual(lines.map { $0["type"] as? String }, ["progress", "values", "badge"])
        XCTAssertEqual(lines[0]["used"] as? Double, 25)
        XCTAssertEqual(lines[0]["format"] as? String, "percent")
        let values = try XCTUnwrap(lines[1]["values"] as? [[String: Any]])
        XCTAssertEqual(values[0]["kind"] as? String, "dollars")
        XCTAssertEqual(values[1]["label"] as? String, "tokens")
        XCTAssertEqual(lines[2]["text"] as? String, "Off")
    }

    func testHistoryDaysAreKeyedByDayInTheSourceCalendar() throws {
        var calendar = Calendar.utc
        let dayStart = try XCTUnwrap(TokenCentralISO8601.date(from: "2026-11-24T00:00:00Z"))
        var history = UsageHistory(calendar: calendar, asOf: dayStart.addingTimeInterval(43_200))
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        var totals = UsageTotals()
        totals.values[.spend] = 2
        totals.values[.tokens] = 471
        var modelTotals = UsageTotals()
        modelTotals.values[.tokens] = 245
        history.days[dayStart] = UsageDay(totals: totals, byModel: ["muse-spark": modelTotals])

        let data = try UsageSyncWireFormat.payload(
            deviceID: "device-1", deviceName: "MacBook", appVersion: "1.0",
            snapshots: [(accountKey: "opencodeGo:acct-1", providerKind: "opencodeGo", snapshot: snapshot(history: history))]
        )

        let payload = try payloadObjects(data)
        let account = try XCTUnwrap((payload["accounts"] as? [[String: Any]])?.first)
        let days = try XCTUnwrap((account["history"] as? [String: Any])?["days"] as? [String: Any])
        let day = try XCTUnwrap(days["2026-11-24"] as? [String: Any])
        let totalsJSON = try XCTUnwrap(day["totals"] as? [String: Double])
        XCTAssertEqual(totalsJSON["spend"], 2)
        XCTAssertEqual(totalsJSON["tokens"], 471)
        let models = try XCTUnwrap(day["byModel"] as? [String: [String: Double]])
        XCTAssertEqual(models["muse-spark"]?["tokens"], 245)
    }

    func testASnapshotWithoutHistoryLeavesTheKeyOut() throws {
        let data = try UsageSyncWireFormat.payload(
            deviceID: "device-1", deviceName: "MacBook", appVersion: "1.0",
            snapshots: [(accountKey: "claude:acct-1", providerKind: "claude", snapshot: snapshot())]
        )
        let account = try XCTUnwrap((try payloadObjects(data)["accounts"] as? [[String: Any]])?.first)
        XCTAssertNil(account["history"])
    }

    func testPollDeviceTokenReadsPendingDeniedAndSuccess() async throws {
        func client(answering body: String, status: Int = 400) -> UsageSyncClient {
            UsageSyncClient(http: RoutingHTTPClient { _ in .json(body, status: status) })
        }

        let pending = try await client(answering: #"{"error":"authorization_pending"}"#).pollDeviceToken(deviceCode: "code")
        XCTAssertNil(pending)

        do {
            _ = try await client(answering: #"{"error":"access_denied"}"#).pollDeviceToken(deviceCode: "code")
            XCTFail("denied sign-in should throw")
        } catch {}

        let token = try await client(answering: #"{"access_token":"token-1","token_type":"Bearer"}"#, status: 200).pollDeviceToken(deviceCode: "code")
        XCTAssertEqual(token?.accessToken, "token-1")
    }

    @MainActor
    func testAPushTheBackendRefusesWithUnauthorizedSignsOut() async throws {
        let vault = InMemoryUsageSyncVault()
        try vault.save(UsageSyncCredential(token: "token-1", userID: "user-1", userName: "Ganidhu"))
        let http = RoutingHTTPClient { _ in .json(#"{"ok":false,"error":"unauthorized"}"#, status: 401) }
        var client = UsageSyncClient(http: http)
        client.syncBaseURL = URL(string: "https://sync.test/tokencentral-sync")!
        let store = UsageSyncStore(
            client: client, vault: vault, defaults: isolatedDefaults(), debounce: 0.05,
            now: { Date(timeIntervalSince1970: 1_781_000_000) }
        )
        XCTAssertEqual(store.signInState, .signedIn(userName: "Ganidhu"))

        store.push(snapshots: [(accountKey: "claude:acct-1", providerKind: "claude", snapshot: snapshot())])
        for _ in 0..<40 where store.signInState != .signedOut {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(store.signInState, .signedOut)
        XCTAssertNil(try vault.load())
    }

    @MainActor
    func testAnUnchangedPayloadIsNotPushedAgain() async throws {
        let vault = InMemoryUsageSyncVault()
        try vault.save(UsageSyncCredential(token: "token-1", userID: "user-1", userName: nil))
        let http = RoutingHTTPClient { _ in .json(#"{"ok":true,"accounts":1}"#) }
        var client = UsageSyncClient(http: http)
        client.syncBaseURL = URL(string: "https://sync.test/tokencentral-sync")!
        let store = UsageSyncStore(client: client, vault: vault, defaults: isolatedDefaults(), debounce: 0.02)

        store.push(snapshots: [(accountKey: "claude:acct-1", providerKind: "claude", snapshot: snapshot())])
        for _ in 0..<20 where store.lastPushAt == nil {
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertNotNil(store.lastPushAt)
        let pushes = http.requests.count

        store.push(snapshots: [(accountKey: "claude:acct-1", providerKind: "claude", snapshot: snapshot())])
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(http.requests.count, pushes)
    }

    @MainActor
    func testSigningOutDuringTheDebounceDropsTheQueuedPush() async throws {
        let vault = InMemoryUsageSyncVault()
        try vault.save(UsageSyncCredential(token: "token-1", userID: "user-1", userName: nil))
        let http = RoutingHTTPClient { _ in .json(#"{"ok":true,"accounts":1}"#) }
        var client = UsageSyncClient(http: http)
        client.syncBaseURL = URL(string: "https://sync.test/tokencentral-sync")!
        let store = UsageSyncStore(client: client, vault: vault, defaults: isolatedDefaults(), debounce: 0.2)

        store.push(snapshots: [(accountKey: "claude:acct-1", providerKind: "claude", snapshot: snapshot())])
        store.signOut()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(http.requests.isEmpty)
    }

    @MainActor
    func testRemovingTheLastAccountStillPushesTheEmptyListThatPrunesIt() async throws {
        let vault = InMemoryUsageSyncVault()
        try vault.save(UsageSyncCredential(token: "token-1", userID: "user-1", userName: nil))
        let http = RoutingHTTPClient { _ in .json(#"{"ok":true,"accounts":0}"#) }
        var client = UsageSyncClient(http: http)
        client.syncBaseURL = URL(string: "https://sync.test/tokencentral-sync")!
        let store = UsageSyncStore(client: client, vault: vault, defaults: isolatedDefaults(), debounce: 0.02)

        store.push(snapshots: [])
        for _ in 0..<20 where store.lastPushAt == nil {
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertNotNil(store.lastPushAt)
        let body = try XCTUnwrap(http.requests.last?.body)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual((json["accounts"] as? [[String: Any]])?.isEmpty, true)
    }
}
