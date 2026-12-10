import AppKit
import MiyuCore

/// Editorial warm-paper look: archival ivory washi with fine grain, Iowan Old Style serif type,
/// recessed stationery search well, vermilion hanko bookmark selection and letterpress keycaps.
final class PapelRenderer: ThemeRenderer {
    private let grain = Candy.grain(alpha: 0.032)

    private static let paperFill = NSColor(hex: 0xF6F1E7)
    private static let wellFill = NSColor(hex: 0xEFE8DA)
    private static let wellBorder = NSColor(hex: 0xD2C6B2)
    private static let selectionFill = NSColor(hex: 0xEAE0CF)
    private static let selectionBorder = NSColor(hex: 0xD4C5AE)
    private static let defaultVermilion = NSColor(hex: 0xB53826)
    private static let defaultMatchInk = NSColor(hex: 0xA62C1B)
    private static let keycapFace = NSColor(hex: 0xFBF8F1)
    private static let keycapEdge = NSColor(hex: 0xC2B49E)
    private static let keycapShadow = NSColor(hex: 0xDDD3C1)

    let accentInk: NSColor
    private let matchInk: NSColor

    private static var serifCache: [Int: NSFont] = [:]
    private static var monoCache: [Int: NSFont] = [:]

    init(accent: NSColor? = nil) {
        if let custom = accent {
            self.accentInk = Palettes.contrastingMatch(custom, on: Self.paperFill, minRatio: 4.5)
            self.matchInk = Palettes.contrastingMatch(custom, on: Self.selectionFill, minRatio: 4.6)
        } else {
            self.accentInk = Self.defaultVermilion
            self.matchInk = Self.defaultMatchInk
        }
        super.init(id: .papel, palette: Palette(
            background: Self.paperFill,
            solidBackground: Self.paperFill,
            text: NSColor(hex: 0x1D1916),
            secondaryText: NSColor(hex: 0x5C5248),
            accent: accentInk,
            selectedText: NSColor(hex: 0x171310),
            selectedSecondaryText: NSColor(hex: 0x4D4339),
            match: matchInk,
            separator: NSColor(hex: 0xD9CEBC),
            placeholder: NSColor(hex: 0x75695C),
            border: NSColor(hex: 0xC4B6A0),
            keycapFill: NSColor(hex: 0xEFE7D8)
        ), isDark: false)
    }

    override var searchHeight: CGFloat { 64 }
    override var footerHeight: CGFloat { 32 }
    override var cornerRadius: CGFloat { 12 }

    // MARK: - Type

    private static func serif(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded()) * 2 + (bold ? 1 : 0)
        if let f = serifCache[key] { return f }
        let name = bold ? "IowanOldStyle-Bold" : "IowanOldStyle-Roman"
        let font: NSFont
        if let f = NSFont(name: name, size: size) {
            font = f
        } else {
            let sys = NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
            let desc = sys.fontDescriptor.withDesign(.serif) ?? sys.fontDescriptor
            font = NSFont(descriptor: desc, size: size) ?? sys
        }
        serifCache[key] = font
        return font
    }

    private static func mono(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded()) * 2 + (bold ? 1 : 0)
        if let f = monoCache[key] { return f }
        let font = NSFont(name: bold ? "Menlo-Bold" : "Menlo-Regular", size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: bold ? .semibold : .regular)
        monoCache[key] = font
        return font
    }

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont { Self.serif(size, bold: bold) }
    override var searchFont: NSFont { Self.serif(20) }
    override var caret: NSColor { accentInk }
    override var fieldDrawNudge: CGFloat { 1 }
    override var fieldEditNudge: CGFloat { 1 }
    override var placeholderNudge: CGFloat { 1 }

    // MARK: - Chrome

    private func drawPaper(_ r: NSRect) {
        Self.paperFill.setFill()
        r.fill()
        grain.setFill()
        r.fill()
    }

    override func drawBody(_ r: NSRect) { drawPaper(r) }

    override var wellInsetX: CGFloat { 14 }
    override var wellHeight: CGFloat { 42 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (42, 14) }

    override func drawWell(_ r: NSRect) {
        let path = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        Self.wellFill.setFill()
        path.fill()
        let border = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 7.5, yRadius: 7.5)
        Self.wellBorder.setStroke()
        border.lineWidth = 1
        border.stroke()
        SymbolImage.draw("magnifyingglass", pointSize: 16, color: accentInk, weight: .semibold,
                         at: NSPoint(x: r.minX + 21, y: r.midY))
    }

    override func drawFooter(_ r: NSRect) {
        drawPaper(r)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: Self.mono(10.5), .foregroundColor: palette.secondaryText]
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(10, bold: true), .foregroundColor: palette.text]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(20, ceil(size.width) + 10)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        // subtle letterpress base lip
        Self.keycapShadow.setFill()
        NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 1), xRadius: 4, yRadius: 4).fill()
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3.5, yRadius: 3.5)
        Self.keycapFace.setFill()
        path.fill()
        Self.keycapEdge.setStroke()
        path.lineWidth = 1
        path.stroke()
        Self.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        drawPaper(r)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        drawCentered(title, in: r, attributes: [.font: Self.serif(12, bold: true), .foregroundColor: palette.text])
    }

    // MARK: - List

    override func drawListEdge(width: CGFloat) {
        palette.separator.setFill()
        NSRect(x: 14, y: 0, width: width - 28, height: 1).fill()
    }

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        let box = content.insetBy(dx: 7, dy: 2)
        let path = NSBezierPath(roundedRect: box, xRadius: 7, yRadius: 7)
        Self.selectionFill.setFill()
        path.fill()
        let stroke = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 6.5, yRadius: 6.5)
        Self.selectionBorder.setStroke()
        stroke.lineWidth = 1
        stroke.stroke()
        // Bookmark bar on the left edge
        let bar = NSRect(x: box.minX + 3, y: box.minY + 6, width: 3, height: max(8, box.height - 12))
        accentInk.setFill()
        NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill()
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [
            .font: Self.serif(size, bold: true),
            .foregroundColor: matchInk,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .underlineColor: matchInk.withAlphaComponent(0.55),
        ]
    }

    override func shortcutAttributes(selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.mono(10.5), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let fg = selected ? palette.selectedSecondaryText : palette.secondaryText
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(9.5), .foregroundColor: fg]
        let label = text.lowercased() as NSString
        let size = label.size(withAttributes: attrs)
        let w = ceil(size.width) + 12
        let rect = NSRect(x: rightX - w, y: midY - 8, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        (selected ? Self.paperFill.withAlphaComponent(0.75) : Self.wellFill.withAlphaComponent(0.85)).setFill()
        path.fill()
        Self.wellBorder.setStroke()
        path.lineWidth = 0.8
        path.stroke()
        Self.drawOptical(text.lowercased(), in: rect, attributes: attrs)
        return w
    }

    override func drawRunningDot(rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let d: CGFloat = 5
        let rect = NSRect(x: rightX - d, y: (midY - d / 2).rounded(), width: d, height: d)
        accentInk.setFill()
        NSBezierPath(ovalIn: rect).fill()
        return d
    }

    override func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let track = NSRect(x: bounds.maxX - 8, y: 6, width: 4, height: bounds.height - 12)
        let th = max(20, track.height * fraction)
        let thumb = NSRect(x: track.minX, y: track.minY + (track.height - th) * position, width: track.width, height: th)
        palette.secondaryText.withAlphaComponent(0.38).setFill()
        NSBezierPath(roundedRect: thumb, xRadius: 2, yRadius: 2).fill()
    }

    // MARK: - Section headers and status

    /// Editorial running head: letterspaced serif capitals with a fine rule out to the margin.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.serif(10, bold: true), .foregroundColor: palette.secondaryText, .kern: 1.4]
        let end = Self.drawSectionLabel(title.uppercased(), in: rect, x: rect.minX + 16, attributes: attrs)
        Self.drawSectionRule(in: rect, fromX: end + 9, color: palette.separator)
    }

    /// A drop of ink with a slightly darker rim, so pale hues still read on ivory.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY)
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
        let rim = NSBezierPath(ovalIn: rect.insetBy(dx: 0.4, dy: 0.4))
        (color.blended(withFraction: 0.35, of: .black) ?? color).setStroke()
        rim.lineWidth = 0.8
        rim.stroke()
        return rect.width
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 3, dy: 3)
        let path = NSBezierPath(roundedRect: box, xRadius: box.width * 0.24, yRadius: box.width * 0.24)
        Self.keycapFace.setFill()
        path.fill()
        let border = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: box.width * 0.24 - 0.5, yRadius: box.width * 0.24 - 0.5)
        Self.keycapEdge.setStroke()
        border.lineWidth = 1
        border.stroke()
        // Deep pigment seal ink darkened slightly so even yellow/green icons stay crisp on ivory paper
        let base = NSColor(hex: color.colors.dark)
        let ink = Palettes.contrastingMatch(base, on: Self.keycapFace, minRatio: 4.8)
        SymbolImage.draw(symbol, pointSize: box.height * 0.48, color: ink, weight: .semibold,
                         at: NSPoint(x: box.midX, y: box.midY))
    }
}
