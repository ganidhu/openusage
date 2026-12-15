import Foundation

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case display
    case alerts
    case advanced
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .display: "Display"
        case .alerts: "Alerts"
        case .advanced: "Advanced"
        case .about: "About"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .display: "menubar.rectangle"
        case .alerts: "bell"
        case .advanced: "wrench.and.screwdriver"
        case .about: "info.circle"
        }
    }

    var isAvailable: Bool { true }
}

@MainActor
enum SettingsDeepLink {
    static var pendingSection: SettingsSection?
}

extension Notification.Name {
    static let tokenCentralRevealSettingsPane = Notification.Name("tokenCentralRevealSettingsPane")
}
