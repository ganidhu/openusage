import Foundation

/// How the menu-bar item renders the chosen readings: `accounts` — the per-account badged columns the
/// account-first dashboard introduced — `classic`, the pre-rebuild OpenUsage strip (bare provider
/// glyphs and values, no badges), or `bars`, the classic compact glyph of up to four progress bars.
/// Chosen in Settings → Display and persisted like the other display toggles; defaults to `accounts`.
enum MenuBarStyle: String, CaseIterable, Hashable, Sendable {
    case accounts
    case classic
    case bars

    var label: String {
        switch self {
        case .accounts: String(localized: "Accounts")
        case .classic: String(localized: "Classic")
        case .bars: String(localized: "Bars")
        }
    }
}

enum MenuBarStyleSetting {
    static let key = "tokencentral.menuBar.style"
}
