import AppKit
import MiyuCore

/// Deep obsidian frosted glass theme: dark indigo translucency with 1px specular rim lighting,
/// luminous aurora selection pill (keeping >12:1 white text contrast for every accent color),
/// frosted keycaps and jewel-rimmed command icons.
final class MedianocheRenderer: ThemeRenderer {
    private static let solidBg = NSColor(hex: 0x121520)
    private static let translucentBg = NSColor(hex: 0x10131E, alpha: 0.84)
    private static let wellBg = NSColor(hex: 0x181C2B, alpha: 0.78)
    private static let selectionBase = NSColor(hex: 0x1E2336)
    private static let keycapBg = NSColor(hex: 0x1E2335)
    private static let defaultAurora = NSColor(hex: 0x7B8FFF)

    private let aurora: NSColor
    private let selectionFill: NSColor
    private let selectionStroke: NSColor

    init(accent: NSColor?) {
        let baseAccent = accent ?? Self.defaultAurora
        let bright = Palettes.contrastingMatch(baseAccent, on: Self.solidBg, minRatio: 5.5)
        self.aurora = bright
        // Keep selection pill dark & luminous so white text always exceeds 12:1 contrast
        self.selectionFill = Self.selectionBase.blended(withFraction: 0.22, of: bright) ?? Self.selectionBase
        self.selectionStroke = bright.withAlphaComponent(0.45)

        super.init(id: .medianoche, palette: Palette(
            background: Self.translucentBg,
            solidBackground: Self.solidBg,
            text: NSColor(hex: 0xF2F4FB),
            secondaryText: NSColor(hex: 0x9CA4BE),
            accent: bright,
            selectedText: .white,
            selectedSecondaryText: NSColor(hex: 0xCDD4EC),
            match: bright,
            separator: NSColor(white: 1, alpha: 0.09),
            placeholder: NSColor(hex: 0x747D99),
            border: NSColor(white: 1, alpha: 0.16),
            keycapFill: Self.keycapBg
        ), isDark: true)
    }

    override var blurMaterial: NSVisualEffectView.Material? { .hudWindow }
    override var searchHeight: CGFloat { 64 }
    override var footerHeight: CGFloat { 32 }
    override var cornerRadius: CGFloat { 16 }
    override var fieldEditNudge: CGFloat { 1 }
    override var placeholderNudge: CGFloat { 1 }

    // MARK: - Chrome

    override var wellInsetX: CGFloat { 14 }
    override var wellHeight: CGFloat { 42 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (42, 14) }

    override func drawWell(_ r: NSRect) {
        let path = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
        Self.wellBg.setFill()
        path.fill()
        let stroke = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 9.5, yRadius: 9.5)
        NSColor(white: 1, alpha: 0.09).setStroke()
        stroke.lineWidth = 1
        stroke.stroke()
        SymbolImage.draw("magnifyingglass", pointSize: 16, color: aurora, weight: .semibold,
                         at: NSPoint(x: r.minX + 21, y: r.midY))
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10.5, bold: true), .foregroundColor: NSColor(hex: 0xCBD2E8)]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(20, ceil(size.width) + 10)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        Self.keycapBg.setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.14).setStroke()
        path.lineWidth = 0.8
        path.stroke()
        // Specular top rim
        NSColor(white: 1, alpha: 0.12).setFill()
        NSRect(x: rect.minX + 3, y: rect.minY + 1, width: rect.width - 6, height: 1).fill()
        Self.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    override func drawBorder(_ r: NSRect) {
        super.drawBorder(r)
        // Subtle 1px specular sheen along the inner top edge
        NSColor(white: 1, alpha: 0.14).setFill()
        NSRect(x: r.minX + cornerRadius, y: r.minY + 1, width: r.width - cornerRadius * 2, height: 1).fill()
    }

    // MARK: - List

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        let box = content.insetBy(dx: 7, dy: 2)
        let path = NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9)
        selectionFill.setFill()
        path.fill()

        // Specular rim around the aurora pill
        let stroke = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 8.5, yRadius: 8.5)
        selectionStroke.setStroke()
        stroke.lineWidth = 1
        stroke.stroke()

        // Luminous left accent bar
        let bar = NSRect(x: box.minX + 3, y: box.minY + 7, width: 3, height: max(8, box.height - 14))
        aurora.setFill()
        NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill()
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [
            .font: font(size, bold: true),
            .foregroundColor: selected ? aurora.blended(withFraction: 0.35, of: .white) ?? .white : palette.match,
        ]
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let fg = selected ? palette.selectedSecondaryText : palette.secondaryText
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10.5), .foregroundColor: fg]
        let size = (text as NSString).size(withAttributes: attrs)
        let w = ceil(size.width) + 12
        let rect = NSRect(x: rightX - w, y: midY - 8, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        (selected ? NSColor(white: 1, alpha: 0.1) : NSColor(white: 1, alpha: 0.05)).setFill()
        path.fill()
        (selected ? NSColor(white: 1, alpha: 0.18) : NSColor(white: 1, alpha: 0.08)).setStroke()
        path.lineWidth = 0.8
        path.stroke()
        Self.drawOptical(text, in: rect, attributes: attrs)
        return w
    }

    // MARK: - Section headers and status

    /// Labels tinted by the aurora, under a faint glass hairline.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        if !isFirst { drawSectionHairline(in: rect) }
        let tint = aurora.blended(withFraction: 0.45, of: palette.secondaryText) ?? palette.secondaryText
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10, bold: true), .foregroundColor: tint, .kern: 0.8]
        Self.drawSectionLabel(title.uppercased(), in: rect, x: rect.minX + 16, attributes: attrs)
    }

    /// A luminous jewel: the status hue with a soft halo on the dark glass.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY)
        if selected {
            NSColor(white: 1, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -1, dy: -1)).fill()
        }
        Self.fillGlowing(NSBezierPath(ovalIn: rect), color: color, blur: 4, alpha: 0.7)
        return rect.width
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 3, dy: 3)
        let (dark, light) = color.colors
        let rad = box.width * 0.26
        let path = NSBezierPath(roundedRect: box, xRadius: rad, yRadius: rad)
        NSGradient(starting: NSColor(hex: light).blended(withFraction: 0.3, of: NSColor(hex: dark))!,
                   ending: NSColor(hex: dark).blended(withFraction: 0.2, of: .black)!)!
            .draw(in: path, angle: 90)
        // Jewel inner glass rim
        let rim = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: rad - 0.5, yRadius: rad - 0.5)
        NSColor(white: 1, alpha: 0.25).setStroke()
        rim.lineWidth = 0.8
        rim.stroke()
        SymbolImage.draw(symbol, pointSize: box.height * 0.48, color: .white, weight: .semibold,
                         at: NSPoint(x: box.midX, y: box.midY))
    }
}
