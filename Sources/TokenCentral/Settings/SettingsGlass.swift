import AppKit
import CoreImage.CIFilterBuiltins
import QuartzCore
import SwiftUI

struct SettingsGlassBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("settingsLiquidGlassAmount") private var liquidGlassAmount = 0.0
    @AppStorage("settingsLiquidGlassStyle") private var liquidGlassStyle = 0.0
    @AppStorage("settingsLiquidGlassTint") private var liquidGlassTint = 0.0

    final class Coordinator {
        var observers: [NSObjectProtocol] = []

        deinit {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        let blur = NSVisualEffectView()
        blur.identifier = NSUserInterfaceItemIdentifier("settingsBlur")
        blur.autoresizingMask = [.width, .height]
        host.addSubview(blur)

        if #available(macOS 26.0, *) {
            let glass = AlwaysActiveGlassEffectView()
            glass.identifier = NSUserInterfaceItemIdentifier("settingsGlass")
            glass.autoresizingMask = [.width, .height]
            glass.contentView = NSView()
            host.addSubview(glass)
        }

        configure(host)
        observeFocusChanges(host, context: context)
        return host
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(nsView)
        observeFocusChanges(nsView, context: context)
    }

    private func observeFocusChanges(_ host: NSView, context: Context) {
        guard context.coordinator.observers.isEmpty else { return }
        let names: [Notification.Name] = [
            NSWindow.didResignKeyNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignMainNotification,
            NSWindow.didBecomeMainNotification,
            NSApplication.didResignActiveNotification,
            NSApplication.didBecomeActiveNotification
        ]
        for name in names {
            let observer = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak host] _ in
                guard let host else { return }
                Self.lockActiveLook(on: host)
            }
            context.coordinator.observers.append(observer)
        }
    }

    private func configure(_ host: NSView) {
        let appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        if let blur = host.subviews.first(where: { $0.identifier?.rawValue == "settingsBlur" }) as? NSVisualEffectView {
            blur.frame = host.bounds
            blur.material = colorScheme == .light ? .fullScreenUI : material
            blur.blendingMode = blendingMode
            blur.state = .active
            blur.isEmphasized = true
            blur.appearance = appearance
            blur.alphaValue = 1
        }

        if #available(macOS 26.0, *),
           let glass = host.subviews.first(where: { $0.identifier?.rawValue == "settingsGlass" }) as? NSGlassEffectView {
            glass.frame = host.bounds
            glass.appearance = appearance
            glass.alphaValue = liquidGlassAmount
            glass.style = liquidGlassStyle < 0.5 ? .clear : .regular
            glass.tintColor = NSColor.black.withAlphaComponent(liquidGlassTint)
            Self.lockGlassEffect(glass)
        }
    }

    fileprivate static func lockActiveLook(on host: NSView) {
        if let blur = host.subviews.first(where: { $0.identifier?.rawValue == "settingsBlur" }) as? NSVisualEffectView {
            blur.state = .active
            blur.isEmphasized = true
        }
        if #available(macOS 26.0, *),
           let glass = host.subviews.first(where: { $0.identifier?.rawValue == "settingsGlass" }) as? NSGlassEffectView {
            lockGlassEffect(glass)
        }
    }

    @available(macOS 26.0, *)
    fileprivate static func lockGlassEffect(_ glass: NSGlassEffectView) {
        glass.setValue(false, forKey: "_subduedState")
        glass.setValue(false, forKey: "_scrimState")
    }
}

@available(macOS 26.0, *)
private final class AlwaysActiveGlassEffectView: NSGlassEffectView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        SettingsGlassBackground.lockGlassEffect(self)
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        SettingsGlassBackground.lockGlassEffect(self)
    }

    @objc func _windowChangedKeyState() {
        SettingsGlassBackground.lockGlassEffect(self)
    }
}


// Progressive edge blur adapted from usagimaru/ProgressiveBlur.
// It uses the public Core Image CIMaskedVariableBlur filter as a CALayer
// background filter, driven by a grayscale vertical mask.
enum TokenCentralProgressiveBlurEdge {
    case top
    case bottom
}

struct TokenCentralProgressiveBlur: NSViewRepresentable {
    var edge: TokenCentralProgressiveBlurEdge
    var maxBlurRadius: CGFloat = 18

    func makeNSView(context: Context) -> TokenCentralProgressiveBlurNSView {
        TokenCentralProgressiveBlurNSView(edge: edge, maxBlurRadius: maxBlurRadius)
    }

    func updateNSView(_ nsView: TokenCentralProgressiveBlurNSView, context: Context) {
        nsView.configure(edge: edge, maxBlurRadius: maxBlurRadius)
    }
}

final class TokenCentralProgressiveBlurNSView: NSView {
    private var edge: TokenCentralProgressiveBlurEdge
    private var maxBlurRadius: CGFloat
    private var lastMaskSize: CGSize = .zero

    init(edge: TokenCentralProgressiveBlurEdge, maxBlurRadius: CGFloat) {
        self.edge = edge
        self.maxBlurRadius = maxBlurRadius
        super.init(frame: .zero)
        prepareLayer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        applyFilterIfNeeded(force: bounds.size != lastMaskSize)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyFilterIfNeeded(force: true)
    }

    func configure(edge: TokenCentralProgressiveBlurEdge, maxBlurRadius: CGFloat) {
        let changed = self.edge != edge || self.maxBlurRadius != maxBlurRadius
        self.edge = edge
        self.maxBlurRadius = maxBlurRadius
        applyFilterIfNeeded(force: changed)
    }

    private func prepareLayer() {
        wantsLayer = true
        layerUsesCoreImageFilters = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    private func applyFilterIfNeeded(force: Bool) {
        guard force, bounds.width > 1, bounds.height > 1, let layer else { return }
        guard let filter = CIFilter(name: "CIMaskedVariableBlur"),
              let maskImage = makeMaskImage(size: bounds.size) else { return }

        filter.setDefaults()
        filter.setValue(maskImage, forKey: "inputMask")
        filter.setValue(maxBlurRadius, forKey: kCIInputRadiusKey)
        layer.backgroundFilters = [filter]
        lastMaskSize = bounds.size
    }

    private func makeMaskImage(size: CGSize) -> CIImage? {
        let width = max(2, Int(size.width.rounded(.up)))
        let height = max(2, Int(size.height.rounded(.up)))
        let colorSpace = CGColorSpaceCreateDeviceGray()

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        // White = maximum blur, black = clear. Keep a short fully blurred shelf
        // at the edge, then ease out so text seems to disappear into the chrome.
        let values: [CGFloat] = [1.00, 1.00, 0.92, 0.72, 0.48, 0.26, 0.10, 0.025, 0.00]
        let locations: [CGFloat] = [0.00, 0.12, 0.24, 0.39, 0.54, 0.68, 0.80, 0.91, 1.00]
        let colors = values.map { CGColor(gray: $0, alpha: 1) } as CFArray

        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: colors,
            locations: locations
        ) else { return nil }

        let midX = CGFloat(width) / 2
        let top = CGPoint(x: midX, y: CGFloat(height))
        let bottom = CGPoint(x: midX, y: 0)

        switch edge {
        case .top:
            context.drawLinearGradient(gradient, start: top, end: bottom, options: [])
        case .bottom:
            context.drawLinearGradient(gradient, start: bottom, end: top, options: [])
        }

        guard let cgImage = context.makeImage() else { return nil }
        return CIImage(cgImage: cgImage)
    }
}

