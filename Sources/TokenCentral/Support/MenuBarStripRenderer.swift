import AppKit
import SwiftUI

@MainActor
enum MenuBarStripRenderer {
    static func image(for content: MenuBarContent, style: MenuBarStyle) -> NSImage? {
        guard !content.isEmpty else { return content.updateAvailable ? appIconWithUpdateDot : nil }
        switch style {
        case .accounts: return accountsImage(for: content)
        case .classic: return classicImage(for: content)
        case .bars: return barsImage(for: content)
        }
    }

    /// The per-account badged columns the account-first dashboard introduced.
    private static func accountsImage(for content: MenuBarContent) -> NSImage? {
        let columns = MenuBarStripLayout.columns(for: content)
        guard !columns.isEmpty else {
            let fallback = (content.updateAvailable ? appIconWithUpdateDot : appIcon).copy() as? NSImage
            fallback?.accessibilityDescription = content.accessibilityText
            return fallback
        }
        return render(MenuBarAccountStrip(columns: columns, updateAvailable: content.updateAvailable),
                      accessibilityText: content.accessibilityText)
    }

    /// The pre-rebuild OpenUsage strip: bare provider glyphs and values, no account badges — one group
    /// per account, a single large value or a tight trailing stack for two.
    private static func classicImage(for content: MenuBarContent) -> NSImage? {
        // The accounts layout's fitting is conservative here — the badged columns it measures are
        // never narrower than bare glyphs — so nothing it keeps can overflow the classic strip.
        let fitted = MenuBarStripLayout.columns(for: content).flatMap(\.items)
        guard !fitted.isEmpty else {
            let fallback = (content.updateAvailable ? appIconWithUpdateDot : appIcon).copy() as? NSImage
            fallback?.accessibilityDescription = content.accessibilityText
            return fallback
        }
        var fittedContent = content
        fittedContent.items = fitted
        return render(MenuBarClassicStrip(content: fittedContent), accessibilityText: content.accessibilityText)
    }

    /// The classic compact glyph: up to four progress bars in a square. `nil` — so the caller falls
    /// back to the app icon — when no chosen metric is bounded, matching the original behavior.
    private static func barsImage(for content: MenuBarContent) -> NSImage? {
        let fractions = content.items.filter(\.isBounded).prefix(4).map(\.fraction)
        guard !fractions.isEmpty else {
            guard content.updateAvailable else { return nil }
            let fallback = appIconWithUpdateDot.copy() as? NSImage
            fallback?.accessibilityDescription = content.accessibilityText
            return fallback
        }
        let renderer = ImageRenderer(content: MenuBarBars(fractions: fractions, side: 18))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return nil }
        image.isTemplate = true
        image.accessibilityDescription = content.accessibilityText
        guard content.updateAvailable else { return image }
        let dotted = withUpdateDot(image)
        dotted?.accessibilityDescription = content.accessibilityText
        return dotted ?? image
    }

    /// The update dot cut out of a template image's top-LEADING corner. Every bar's fill starts at
    /// the leading edge regardless of its level, so a cutout there hides nothing — while the
    /// trailing corner carries the fill endpoint that tells a nearly full bar from a full one.
    private static func withUpdateDot(_ base: NSImage) -> NSImage? {
        let dotted = NSImage(size: base.size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            base.draw(in: rect)
            let dot = CGRect(x: rect.minX, y: rect.maxY - 5, width: 5, height: 5)
            context.setBlendMode(.clear)
            context.fillEllipse(in: dot.insetBy(dx: -1, dy: -1))
            context.setBlendMode(.normal)
            context.setFillColor(.black)
            context.fillEllipse(in: dot)
            return true
        }
        dotted.isTemplate = true
        return dotted
    }

    private static func render<Content: View>(_ view: Content, accessibilityText: String) -> NSImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let rendered = renderer.cgImage else { return nil }
        let cgImage = trimmedToVisibleContent(rendered) ?? rendered
        let image = NSImage(
            cgImage: cgImage,
            size: NSSize(width: CGFloat(cgImage.width) / renderer.scale, height: CGFloat(cgImage.height) / renderer.scale)
        )
        image.isTemplate = true
        image.accessibilityDescription = accessibilityText
        return image
    }

    static var appIcon: NSImage {
        ProviderMarks.image(for: "tokencentral", side: 18, inset: 0.08)
    }

    /// The app icon at the same size with a dot in its top-right corner, cut out of the mark so the two
    /// never touch.
    static var appIconWithUpdateDot: NSImage {
        let icon = appIcon
        let image = NSImage(size: icon.size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            icon.draw(in: rect)
            let dot = CGRect(x: rect.maxX - 5, y: rect.maxY - 5, width: 5, height: 5)
            context.setBlendMode(.clear)
            context.fillEllipse(in: dot.insetBy(dx: -1, dy: -1))
            context.setBlendMode(.normal)
            context.setFillColor(.black)
            context.fillEllipse(in: dot)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = String(localized: "Update available")
        return image
    }

    nonisolated static func trimmedToVisibleContent(_ image: CGImage) -> CGImage? {
        guard let bounds = visibleBounds(of: image) else { return nil }
        return image.cropping(to: bounds)
    }

    nonisolated static func visibleBounds(of image: CGImage) -> CGRect? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        var alpha = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &alpha, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var minX = width, maxX = -1, minY = height, maxY = -1
        for y in 0..<height {
            let row = y * width
            for x in 0..<width where alpha[row + x] != 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}

private struct MenuBarAccountStrip: View {
    private typealias Layout = MenuBarStripLayout
    let columns: [MenuBarStripLayout.Column]
    let updateAvailable: Bool

    var body: some View {
        HStack(spacing: 0) {
            if updateAvailable {
                Image(nsImage: MenuBarStripRenderer.appIconWithUpdateDot)
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: Layout.markSize, height: Layout.markSize)
            }
            ForEach(columns) { column in
                HStack(spacing: Layout.markGap) {
                    if let provider = column.mark { mark(provider) }
                    VStack(alignment: .trailing, spacing: 0) {
                        ForEach(column.items) { item in
                            Text(item.value).fixedSize()
                                .frame(height: column.items.count == 2 ? 10 : nil)
                        }
                    }
                    .font(Font(column.font))
                    .frame(width: column.width, alignment: .trailing)
                }
                .padding(.leading, column.gap)
            }
        }
        .foregroundStyle(.black)
        .lineLimit(1)
        .fixedSize()
        .compositingGroup()
    }

    private func mark(_ provider: Provider) -> some View {
        let overhang = AccountBadge.overhang(for: provider.badge)
        return Image(nsImage: ProviderMarks.image(for: provider.icon, side: Layout.markSize, inset: 0.04))
            .renderingMode(.template)
            .overlay(alignment: .bottomTrailing) {
                if let badge = provider.badge {
                    AccountBadge(text: badge)
                        .offset(x: overhang.width, y: overhang.height)
                }
            }
            .compositingGroup()
            .padding(.trailing, overhang.width)
            .padding(.vertical, overhang.height)
    }
}

/// The pre-rebuild strip, verbatim from the OpenUsage text style: groups spaced 11 apart, each a
/// 16-point provider glyph (no account badge) and its bare values — one large at 12pt bold, two or
/// more stacked trailing at 9pt semibold.
private struct MenuBarClassicStrip: View {
    let content: MenuBarContent

    var body: some View {
        HStack(spacing: 11) {
            if content.updateAvailable {
                Image(nsImage: MenuBarStripRenderer.appIconWithUpdateDot)
                    .renderingMode(.template)
                    .frame(width: Self.glyphSide, height: Self.glyphSide)
            }
            ForEach(groups, id: \.id) { group in
                HStack(spacing: 4) {
                    glyph(group.provider)
                    metricsView(group.items)
                }
            }
        }
        .foregroundStyle(.black)
        .monospacedDigit()
        .padding(.horizontal, 2)
        .padding(.vertical, 1)
        .fixedSize()
    }

    /// One group per account, in the strip's item order.
    private var groups: [(id: String, provider: Provider, items: [MenuBarContent.Item])] {
        var groups: [(id: String, provider: Provider, items: [MenuBarContent.Item])] = []
        for item in content.items {
            if let last = groups.last, last.id == item.provider.id {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((item.provider.id, item.provider, [item]))
            }
        }
        return groups
    }

    @ViewBuilder
    private func metricsView(_ items: [MenuBarContent.Item]) -> some View {
        if items.count <= 1 {
            Text(items.first?.value ?? "")
                .font(.system(size: 12, weight: .bold))
        } else {
            VStack(alignment: .trailing, spacing: -2) {
                ForEach(items) { item in
                    Text(item.value)
                }
            }
            .font(.system(size: 9, weight: .semibold))
            .fixedSize()
        }
    }

    private static let glyphSide: CGFloat = 16

    private func glyph(_ provider: Provider) -> some View {
        Image(nsImage: ProviderMarks.image(for: provider.icon, side: Self.glyphSide, inset: 0.04))
            .renderingMode(.template)
            .frame(width: Self.glyphSide, height: Self.glyphSide)
    }
}

/// Up to four horizontal usage bars in a compact square — the classic Bars style: track 0.16 / fill
/// 1.0 / remainder 0.24 opacity (black, so the template tints them), a rounded leading edge with a
/// small rounded moving edge, and near-full quantization so a 97% bar still shows a visible tail.
private struct MenuBarBars: View {
    let fractions: [Double]
    let side: CGFloat

    var body: some View {
        Canvas { context, size in
            draw(into: &context, size: size)
        }
        .frame(width: side, height: side)
    }

    private func draw(into context: inout GraphicsContext, size: CGSize) {
        let n = max(1, min(4, fractions.count))
        let pad = max(1, (size.width * 0.08).rounded())
        let gap = max(1, (size.width * 0.03).rounded())
        let trackX = pad
        let trackW = size.width - 2 * pad

        let layoutN = CGFloat(max(2, n))
        let trackH = max(1, ((size.height - 2 * pad - (layoutN - 1) * gap) / layoutN).rounded(.down))
        let rx = max(1, (trackH / 3).rounded(.down))

        let totalBarsHeight = CGFloat(n) * trackH + CGFloat(n - 1) * gap
        let yOffset = pad + ((size.height - 2 * pad - totalBarsHeight) / 2).rounded(.down)

        for i in 0..<n {
            let y = yOffset + CGFloat(i) * (trackH + gap) + 1

            context.fill(
                bar(x: trackX, y: y, w: trackW, h: trackH, leading: rx, trailing: rx),
                with: .color(.black.opacity(0.16))
            )

            let fill = MenuBarBarGeometry.fill(trackW: trackW, fraction: i < fractions.count ? fractions[i] : 0)
            if fill.fillW > 0 {
                let trailing = fill.fillW >= trackW ? rx : max(0, (rx * 0.35).rounded(.down))
                context.fill(
                    bar(x: trackX, y: y, w: fill.fillW, h: trackH, leading: rx, trailing: trailing),
                    with: .color(.black)
                )
            }
            if fill.fillW > 0, fill.remainderW > 0, let dividerX = fill.dividerX {
                context.fill(
                    bar(x: trackX + dividerX, y: y, w: fill.remainderW, h: trackH,
                        leading: max(0, (rx * 0.2).rounded(.down)), trailing: rx),
                    with: .color(.black.opacity(0.24))
                )
            }
        }
    }

    private func bar(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, leading: CGFloat, trailing: CGFloat) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: leading,
            bottomLeadingRadius: leading,
            bottomTrailingRadius: trailing,
            topTrailingRadius: trailing
        )
        .path(in: CGRect(x: x, y: y, width: w, height: h))
    }
}

/// Pure fill geometry for the Bars glyph, factored out so the near-full quantization and
/// minimum-visible remainder rules are unit-testable.
enum MenuBarBarGeometry {
    struct Fill: Equatable {
        let fillW: CGFloat
        let remainderW: CGFloat
        let dividerX: CGFloat?
    }

    /// Quantize near-full (0.7–1.0) bars by remainder in 15% steps, so a nearly-full bar still leaves
    /// a visible tail instead of reading as 100%.
    static func visualFraction(_ fraction: Double) -> Double {
        guard fraction.isFinite else { return 0 }
        let clamped = min(1, max(0, fraction))
        if clamped > 0.7, clamped < 1 {
            let remainder = 1 - clamped
            let quantized = min(1, (remainder / 0.15).rounded(.up) * 0.15)
            return max(0, 1 - quantized)
        }
        return clamped
    }

    static func fill(trackW: CGFloat, fraction: Double) -> Fill {
        guard fraction.isFinite, fraction > 0 else { return Fill(fillW: 0, remainderW: 0, dividerX: nil) }
        let visual = visualFraction(fraction)
        if visual >= 1 { return Fill(fillW: trackW, remainderW: 0, dividerX: nil) }
        let minVisible = max(4, (trackW * 0.2).rounded())
        let maxFillW = max(1, trackW - minVisible)
        let fillW = max(1, min(maxFillW, (trackW * CGFloat(visual)).rounded()))
        let trueRemainder = trackW - fillW
        let remainderW = min(trackW - 1, max(trueRemainder, minVisible))
        return Fill(fillW: fillW, remainderW: remainderW, dividerX: trackW - remainderW)
    }
}
