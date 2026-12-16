import Foundation

struct MenuBarContent: Equatable {
    struct Item: Equatable, Identifiable {
        let id: String
        let provider: Provider
        let label: String
        let value: String
        /// Fill of the reading's bar, 0...1 — only meaningful when `isBounded`. Drives the Bars style.
        var fraction: Double = 0
        /// Has a limit, so it can render as a bar. Unbounded values (raw spend, credits) cannot.
        var isBounded = false

        var description: String { "\(provider.fullName) \(label) \(value)" }
    }

    var items: [Item] = []
    var updateAvailable = false
    var availableWidth: CGFloat = .infinity

    var isEmpty: Bool { items.isEmpty }

    var accessibilityText: String {
        let update = updateAvailable ? [String(localized: "Update available")] : []
        return (items.map(\.description) + update).joined(separator: "; ")
    }
}

extension WidgetDataStore {
    /// The editor lists every account, hidden ones included, so they can come back. Keep an
    /// explicitly chosen reading available to deselect even while the account has no value for it.
    func menuBarFamilies(using layout: LayoutStore) -> [DashboardFamily] {
        let selected = Set(layout.state.menuBarSelections.values.joined())
        return families(in: layout.displayGroups, keeping: selected, includingHidden: true)
    }

    /// The status item excludes hidden accounts before any unifying, so a hidden member never
    /// reaches a unified reading either.
    func menuBarItems(using layout: LayoutStore, now: Date = Date()) -> [MenuBarContent.Item] {
        let pinned = Set(layout.state.menuBarSelections.values.joined())
        let accounts = families(in: layout.displayGroups, keeping: pinned).flatMap(\.accounts)
        let selected = Set(accounts.flatMap { layout.menuBarIDs(for: $0) })
        return MenuBarContentBuilder.items(accounts: accounts, selected: selected, limit: layout.menuBarLimit) { line in
            !layout.menuBarPriorityOnly ||
                PriorityItem.Reason(line, now: now, burningFast: burningFast, useItOrLoseIt: showsUseItOrLoseIt) != nil
        }
    }
}

enum MenuBarContentBuilder {
    /// Only accounts with a matching reading count. A unified card is already one account.
    static func items(
        accounts: [DashboardAccount], selected: Set<String>, limit: MenuBarLimit = .all,
        include: (DashboardLine) -> Bool = { _ in true }
    ) -> [MenuBarContent.Item] {
        var items: [MenuBarContent.Item] = []
        var shown = 0
        for account in accounts {
            let readings = account.lines.compactMap { line -> MenuBarContent.Item? in
                guard line.isSelected(in: selected), include(line) else { return nil }
                let data = line.data
                // A reading that stopped reporting has no honest fill: in Remaining mode its empty
                // `used` would draw a full bar, in Used mode an empty one. Bars skips it instead.
                return .init(id: line.id, provider: account.provider, label: data.title, value: data.menuBarValue,
                             fraction: data.fraction, isBounded: data.isBounded && data.hasData)
            }
            guard !readings.isEmpty else { continue }
            items.append(contentsOf: readings)
            shown += 1
            if shown == limit.count { break }
        }
        return items
    }
}
