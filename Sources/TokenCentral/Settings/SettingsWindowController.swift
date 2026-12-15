import AppKit
import SwiftUI

private final class NonDraggableHostingView<Content: View>: NSHostingView<Content> {
    // SwiftUI drag gestures inside a full-size-content window can otherwise
    // bubble into AppKit's background window dragging. Keep content gestures
    // owned by SwiftUI. The native title bar still handles normal window moves.
    override var mouseDownCanMoveWindow: Bool { false }
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    nonisolated(unsafe) private var defaultsObserver: NSObjectProtocol?

    convenience init(container: AppContainer, updater: UpdaterController) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1060, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.title = "TokenCentral Settings"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.hasShadow = true
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 940, height: 640)

        window.isOpaque = true
        window.backgroundColor = Self.adaptiveWindowBackground

        let rootView = SettingsRootView()
            .tokenCentralEnvironment(container, updater: updater)
        let hostingView = NonDraggableHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        window.contentView = hostingView

        self.init(window: window)
        window.delegate = self
        applyStoredAppearance()
        observeAppearanceChanges()
    }

    override init(window: NSWindow?) {
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    nonisolated deinit {
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
        }
    }

    private static let adaptiveWindowBackground = NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
            return NSColor(red: 4.0 / 255.0, green: 5.0 / 255.0, blue: 5.0 / 255.0, alpha: 1)
        }
        return NSColor(red: 213.0 / 255.0, green: 214.0 / 255.0, blue: 208.0 / 255.0, alpha: 1)
    }

    private func observeAppearanceChanges() {
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.applyStoredAppearance()
            }
        }
    }

    private func applyStoredAppearance() {
        guard let window else { return }
        window.appearance = AppearanceSetting.current.nsAppearance

        let transparencyEnabled = UserDefaults.standard.bool(forKey: "settingsTransparencyEnabled")
        window.isOpaque = !transparencyEnabled
        window.backgroundColor = transparencyEnabled ? .clear : Self.adaptiveWindowBackground
        window.invalidateShadow()
    }

    func present(section: SettingsSection? = nil) {
        if let section {
            NotificationCenter.default.post(name: .tokenCentralRevealSettingsPane, object: section.rawValue)
        }
        NSApp.setActivationPolicy(.regular)
        applyStoredAppearance()
        if let window, !window.isVisible {
            let mouseLocation = NSEvent.mouseLocation
            let targetScreen = NSScreen.screens.first { $0.frame.contains(mouseLocation) } ?? NSScreen.main
            if let visibleFrame = targetScreen?.visibleFrame {
                window.setFrameOrigin(
                    NSPoint(
                        x: visibleFrame.midX - window.frame.width / 2,
                        y: visibleFrame.midY - window.frame.height / 2
                    )
                )
            }
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        Task { @MainActor in
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

extension SettingsWindowController {
    nonisolated(unsafe) private static var sharedInstance: SettingsWindowController?

    /// Whether the settings window is on screen — the updater leaves regular mode alone while it is.
    @MainActor static var isVisible: Bool {
        sharedInstance?.window?.isVisible ?? false
    }

    /// Called once at launch with the app's environment owners; later presentations reuse the window.
    static func configure(container: AppContainer, updater: UpdaterController) {
        guard sharedInstance == nil else { return }
        sharedInstance = SettingsWindowController(container: container, updater: updater)
    }

    /// Opens the settings window, optionally deep-linked to a pane. The link is recorded even before
    /// `configure`, so it can never be dropped; the window is a safe no-op until then.
    static func presentSettings(section: SettingsSection? = nil) {
        if let section {
            SettingsDeepLink.pendingSection = section
        }
        sharedInstance?.present(section: section)
    }
}
