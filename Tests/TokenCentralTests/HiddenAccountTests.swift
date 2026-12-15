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
