import XCTest
@testable import TokenCentral

@MainActor
final class HiddenAccountTests: XCTestCase {
    private func harness() throws -> (container: AppContainer, accounts: AccountStore, account: Account) {
        let defaults = isolatedDefaults()
        let accounts = AccountStore(defaults: defaults, vault: InMemoryCredentialVault())
        let account = try accounts.add(kind: .claude, label: "Personal", credential: .apiKey("unused"))
        let container = AppContainer.forTesting(accounts: accounts, defaults: defaults)
        container.dataStore.snapshots[account.cardID] = ProviderSnapshot(
            providerID: account.cardID, displayName: "Claude", lines: [.percent("Weekly", 30)]
        )
        return (container, accounts, account)
    }

    func testHiddenAccountsLeaveTheDashboardButStayInCustomize() throws {
        let (container, accounts, account) = try harness()
        XCTAssertEqual(container.dataStore.families(in: container.layout.displayGroups).flatMap(\.accounts).map(\.id), [account.cardID])

        accounts.setHidden(account.id, true)
        XCTAssertEqual(container.dataStore.families(in: container.layout.displayGroups).flatMap(\.accounts).map(\.id), [])
        XCTAssertEqual(container.dataStore.families(in: container.layout.displayGroups, includingHidden: true).flatMap(\.accounts).map(\.id), [account.cardID])
    }

    func testHiddenAccountsLeaveTheMenuBarStrip() throws {
        let (container, accounts, account) = try harness()
        XCTAssertFalse(container.dataStore.menuBarItems(using: container.layout).isEmpty)

        accounts.setHidden(account.id, true)
        XCTAssertTrue(container.dataStore.menuBarItems(using: container.layout).isEmpty)
        // The editor still lists the account so it can come back.
        XCTAssertEqual(container.dataStore.menuBarFamilies(using: container.layout).flatMap(\.accounts).map(\.id), [account.cardID])
    }

    func testAHiddenMemberNeverReachesAUnifiedMenuBarReading() throws {
        let defaults = isolatedDefaults()
        let accounts = AccountStore(defaults: defaults, vault: InMemoryCredentialVault())
        let low = try accounts.add(kind: .claude, label: "Low", credential: .apiKey("one"))
        let high = try accounts.add(kind: .claude, label: "High", credential: .apiKey("two"))
        let container = AppContainer.forTesting(accounts: accounts, defaults: defaults)
        container.dataStore.snapshots[low.cardID] = ProviderSnapshot(
            providerID: low.cardID, displayName: "Claude", lines: [.percent("Weekly", 20)]
        )
        container.dataStore.snapshots[high.cardID] = ProviderSnapshot(
            providerID: high.cardID, displayName: "Claude", lines: [.percent("Weekly", 80)]
        )
        container.layout.setUnifiesAccounts(true, of: .claude)
        let unified = container.dataStore.menuBarItems(using: container.layout)
        XCTAssertEqual(unified.count, 1)
        XCTAssertEqual(unified[0].value, "50%")

        accounts.setHidden(high.id, true)
        let items = container.dataStore.menuBarItems(using: container.layout)
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(items[0].id.hasPrefix(low.cardID), "the surviving reading is the visible account's own")
        XCTAssertEqual(container.dataStore.data(for: container.layout.displayGroups.flatMap(\.metrics).first { $0.key == "weekly" }!).used, 20)

        accounts.setHidden(low.id, true)
        XCTAssertTrue(container.dataStore.menuBarItems(using: container.layout).isEmpty,
                      "with every member hidden the unified reading leaves the menu bar")
    }

    func testHidingPersistsAndLegacyAccountsDecodeVisible() throws {
        let legacy = Data("""
        {"id":"\(UUID().uuidString)","kind":"claude","label":"Personal","addedAt":0}
        """.utf8)
        let decoded = try JSONDecoder().decode(Account.self, from: legacy)
        XCTAssertFalse(decoded.isHidden)

        var account = decoded
        account.isHidden = true
        let roundTripped = try JSONDecoder().decode(Account.self, from: JSONEncoder().encode(account))
        XCTAssertTrue(roundTripped.isHidden)
    }

    func testSetHiddenPersistsAcrossStoreReloads() throws {
        let defaults = isolatedDefaults()
        let accounts = AccountStore(defaults: defaults, vault: InMemoryCredentialVault())
        let account = try accounts.add(kind: .claude, label: "Personal", credential: .apiKey("unused"))
        accounts.setHidden(account.id, true)
        let reloaded = AccountStore(defaults: defaults, vault: InMemoryCredentialVault())
        XCTAssertTrue(reloaded.accounts.first(where: { $0.id == account.id })?.isHidden == true)
    }
}
