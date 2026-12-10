import AppKit
import MiyuCore

/// Dieter Rams / Braun industrial hardware theme: matte warm-stone chassis with perforated top
/// strip, recessed dark OLED search display, Braun signal-orange LED accents, matte charcoal
/// selection bar and sculpted mechanical keycaps.
final class EstudioRenderer: ThemeRenderer {
    private static let chassis = NSColor(hex: 0xEAE8E3)
    private static let chassisTop = NSColor(hex: 0xE2DFD9)
    private static let wellScreen = NSColor(hex: 0x1B1D1F)
    private static let wellBezel = NSColor(hex: 0x111214)
    private static let selectionFill = NSColor(hex: 0x222427)
    private static let defaultLedOrange = NSColor(hex: 0xFF6A2A)
    private static let defaultMatchLightBg = NSColor(hex: 0xB33404)
    private static let defaultMatchDarkBg = NSColor(hex: 0xFF8C4E)
    private static let keycapTop = NSColor(hex: 0xF7F6F2)
    private static let keycapBase = NSColor(hex: 0xC6C1B8)
    private static let keycapStroke = NSColor(hex: 0xB0ABA2)
    private static let wellInnerShadow = NSGradient(starting: NSColor(white: 0, alpha: 0.55), ending: NSColor(white: 0, alpha: 0))!
    private static let headerGradient = Aqua.gradient([(0xECEAE5, 0), (0xE0DDD6, 1)])
    private static let buttonGradient = Aqua.gradient([(0xF7F6F2, 0), (0xE4E1DA, 1)])

    let ledColor: NSColor
    private let matchLightBg: NSColor
    private let matchDarkBg: NSColor

    private static var sansCache: [Int: NSFont] = [:]
    private static var monoCache: [Int: NSFont] = [:]

    init(accent: NSColor? = nil) {
        if let custom = accent {
            self.ledColor = custom
            self.matchLightBg = Palettes.contrastingMatch(custom, on: Self.chassis, minRatio: 4.8)
            self.matchDarkBg = Palettes.contrastingMatch(custom, on: Self.selectionFill, minRatio: 5.0)
        } else {
            self.ledColor = Self.defaultLedOrange
            self.matchLightBg = Self.defaultMatchLightBg
            self.matchDarkBg = Self.defaultMatchDarkBg
        }
        super.init(id: .estudio, palette: Palette(
            background: Self.chassis,
            solidBackground: Self.chassis,
            text: NSColor(hex: 0x171717),
            secondaryText: NSColor(hex: 0x52504B),
            accent: matchLightBg,
            selectedText: NSColor(hex: 0xF6F5F1),
            selectedSecondaryText: NSColor(hex: 0xB7BAC0),
            match: matchLightBg,
            separator: NSColor(hex: 0xCFCBC2),
            placeholder: NSColor(hex: 0x9BA0A8),
            border: NSColor(hex: 0xAEAAA0),
            keycapFill: NSColor(hex: 0xDFDCD5)
        ), isDark: false)
    }

    override var titleBarHeight: CGFloat { 22 }
    override var searchHeight: CGFloat { 62 }
    override var footerHeight: CGFloat { 32 }
    override var cornerRadius: CGFloat { 10 }

    // MARK: - Type

    private static func sans(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded()) * 2 + (bold ? 1 : 0)
        if let f = sansCache[key] { return f }
        let name = bold ? "AvenirNext-DemiBold" : "AvenirNext-Medium"
        let f = NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: bold ? .semibold : .medium)
        sansCache[key] = f
        return f
    }

    private static func mono(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded()) * 2 + (bold ? 1 : 0)
        if let f = monoCache[key] { return f }
        let f = NSFont(name: bold ? "Menlo-Bold" : "Menlo-Regular", size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
        monoCache[key] = f
        return f
    }

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont { Self.sans(size, bold: bold) }
    override var searchFont: NSFont { Self.sans(19) }
    /// Bright ivory text inside the recessed dark OLED search well.
    override var fieldText: NSColor { NSColor(hex: 0xF5F4F0) }
    override var caret: NSColor { ledColor }
    override var fieldDrawNudge: CGFloat { 1.5 }
    override var fieldEditNudge: CGFloat { 1.5 }
    override var placeholderNudge: CGFloat { 1.5 }

    // MARK: - Chrome

    private func drawStrip(_ r: NSRect, label: String) {
        Self.headerGradient.draw(in: r, angle: 90)
        // Top chassis specular bevel
        NSColor(white: 1, alpha: 0.7).setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()

        // Left Braun speaker grille micro-perforations (2 rows × 5 dots)
        let dotColor = NSColor(hex: 0x7A766E)
        dotColor.setFill()
        for col in 0..<5 {
            for row in 0..<2 {
                let x = r.minX + 14 + CGFloat(col) * 5
                let y = r.midY - 3.2 + CGFloat(row) * 4.5
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 2, height: 2)).fill()
            }
        }

        // Centered technical hardware engraving
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Self.mono(10, bold: true),
            .foregroundColor: NSColor(hex: 0x4E4C47),
            .kern: 1.2,
        ]
        drawCentered(label, in: r, attributes: attrs)

        // Right power LED
        let led = NSRect(x: r.maxX - 18, y: r.midY - 3, width: 6, height: 6)
        ledColor.setFill()
        NSBezierPath(ovalIn: led).fill()
        NSColor(hex: 0x992D05, alpha: 0.5).setStroke()
        let ring = NSBezierPath(ovalIn: led.insetBy(dx: 0.25, dy: 0.25))
        ring.lineWidth = 0.7
        ring.stroke()

        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
    }

    override func drawTitleBar(_ tb: NSRect) { drawStrip(tb, label: "MIYUCAST · 01") }

    override func drawBody(_ r: NSRect) {
        Self.chassis.setFill()
        r.fill()
    }

    override var wellInsetX: CGFloat { 14 }
    override var wellHeight: CGFloat { 42 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (40, 14) }

    override func drawWell(_ r: NSRect) {
        // Bottom white machined highlight lip
        NSColor(white: 1, alpha: 0.75).setFill()
        NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: 1), xRadius: 7, yRadius: 7).fill()

        // Dark anodized OLED window
        let outer = NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7)
        Self.wellScreen.setFill()
        outer.fill()

        NSGraphicsContext.saveGraphicsState()
        outer.addClip()
        Self.wellInnerShadow.draw(in: NSRect(x: r.minX, y: r.minY, width: r.width, height: 5), angle: 90)
        NSGraphicsContext.restoreGraphicsState()

        let bezel = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 6.5, yRadius: 6.5)
        Self.wellBezel.setStroke()
        bezel.lineWidth = 1
        bezel.stroke()

        SymbolImage.draw("magnifyingglass", pointSize: 16, color: ledColor, weight: .bold,
                         at: NSPoint(x: r.minX + 20, y: r.midY))
    }

    override func drawFooter(_ r: NSRect) {
        Self.chassisTop.setFill()
        r.fill()
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
        NSColor(white: 1, alpha: 0.6).setFill()
        NSRect(x: r.minX, y: r.minY + 1, width: r.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: Self.mono(10.5), .foregroundColor: palette.secondaryText]
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(10, bold: true), .foregroundColor: palette.text]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(20, ceil(size.width) + 10)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        // Tactile sculpted lower bevel
        Self.keycapBase.setFill()
        NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 1.5), xRadius: 3.5, yRadius: 3.5).fill()
        let face = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
        Self.keycapTop.setFill()
        face.fill()
        Self.keycapStroke.setStroke()
        face.lineWidth = 0.8
        face.stroke()
        Self.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        drawStrip(r, label: title.uppercased())
    }

    // MARK: - List

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        let box = content.insetBy(dx: 7, dy: 2)
        let path = NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7)
        Self.selectionFill.setFill()
        path.fill()
        // Subtle machined top sheen
        NSColor(white: 1, alpha: 0.08).setStroke()
        let rim = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 6.5, yRadius: 6.5)
        rim.lineWidth = 1
        rim.stroke()
        // Indicator LED pill on the left
        let led = NSRect(x: box.minX + 3, y: box.minY + 7, width: 3, height: max(8, box.height - 14))
        ledColor.setFill()
        NSBezierPath(roundedRect: led, xRadius: 1.5, yRadius: 1.5).fill()
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [
            .font: Self.sans(size, bold: true),
            .foregroundColor: selected ? matchDarkBg : matchLightBg,
        ]
    }

    override func shortcutAttributes(selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.mono(10.5), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let fg = selected ? palette.selectedSecondaryText : palette.secondaryText
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(9.5, bold: true), .foregroundColor: fg]
        let label = text.uppercased() as NSString
        let size = label.size(withAttributes: attrs)
        let w = ceil(size.width) + 12
        let rect = NSRect(x: rightX - w, y: midY - 8, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
        (selected ? NSColor(white: 1, alpha: 0.1) : NSColor(white: 0, alpha: 0.04)).setFill()
        path.fill()
        (selected ? NSColor(white: 1, alpha: 0.24) : palette.separator).setStroke()
        path.lineWidth = 0.8
        path.stroke()
        Self.drawOptical(text.uppercased(), in: rect, attributes: attrs)
        return w
    }

    override func drawRunningDot(rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let d: CGFloat = 5
        let rect = NSRect(x: rightX - d, y: (midY - d / 2).rounded(), width: d, height: d)
        (selected ? ledColor : matchLightBg).setFill()
        NSBezierPath(ovalIn: rect).fill()
        return d
    }

    // MARK: - Section headers and status

    /// An engraved panel legend; between sections it sits under a machined groove.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        if !isFirst {
            drawSectionHairline(in: rect, color: Self.keycapStroke)
            drawSectionHairline(in: rect.offsetBy(dx: 0, dy: 1), color: NSColor(white: 1, alpha: 0.7))
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(9, bold: true), .foregroundColor: palette.secondaryText, .kern: 1.2]
        Self.drawSectionLabel(title.uppercased(), in: rect, x: rect.minX + 16, attributes: attrs)
    }

    /// An indicator LED: set in a dark bezel on the chassis, glowing brighter on the charcoal bar.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY)
        if !selected {
            Self.wellBezel.withAlphaComponent(0.35).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -1, dy: -1)).fill()
        }
        Self.fillGlowing(NSBezierPath(ovalIn: rect), color: color, blur: selected ? 4 : 2, alpha: selected ? 0.9 : 0.5)
        return rect.width
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 3, dy: 3)
        let disc = NSBezierPath(ovalIn: box)
        Self.buttonGradient.draw(in: disc, angle: 90)
        let ring = NSBezierPath(ovalIn: box.insetBy(dx: 0.5, dy: 0.5))
        Self.keycapStroke.setStroke()
        ring.lineWidth = 1
        ring.stroke()
        let symColor = color == .orange ? matchLightBg
            : Palettes.contrastingMatch(NSColor(hex: color.colors.dark), on: Self.keycapTop, minRatio: 4.8)
        SymbolImage.draw(symbol, pointSize: box.height * 0.46, color: symColor, weight: .bold,
                         at: NSPoint(x: box.midX, y: box.midY))
    }
}
