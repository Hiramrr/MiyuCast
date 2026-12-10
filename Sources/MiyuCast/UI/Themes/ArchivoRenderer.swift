import AppKit
import MiyuCore

/// hiram's site («archivo»): soft white or soft black paper with grain, Katagami type, candy
/// buttons for commands and the search, and the site's glossy pill as the selection (black
/// `.mbtn.is-active` on light paper, white `.mbtn` on dark). Light, dark, or following the system.
final class ArchivoRenderer: ThemeRenderer {
    private let grain: NSColor
    private static let defaultSearchCandy = NSColor(hex: 0x28C6FF)
    private let customAccent: NSColor?
    private let searchCandyImage: NSImage

    init(id: ThemeID, dark: Bool, accent: NSColor? = nil) {
        grain = Candy.grain(alpha: dark ? 0.04 : 0.05)
        customAccent = accent
        let candyColor = accent ?? Self.defaultSearchCandy
        let d: CGFloat = 36
        let pad = Self.searchCandyPad
        searchCandyImage = Bitmap.render(width: d + pad * 2, height: d + pad * 2) { _ in
            Candy.button(NSRect(x: pad, y: pad, width: d, height: d),
                         color: candyColor, symbol: "magnifyingglass", symbolScale: 0.42)
        }
        let bg = dark ? NSColor(hex: 0x0E0E0E) : NSColor(hex: 0xFAFAF9)
        let accentColor: NSColor
        let matchColor: NSColor
        if let accent {
            accentColor = accent
            matchColor = Palettes.contrastingMatch(accent, on: bg, minRatio: 4.6)
        } else {
            accentColor = dark ? NSColor(hex: 0xF2F2F2) : NSColor(hex: 0x111111)
            matchColor = accentColor
        }
        let palette = dark
            ? Palette(background: bg, solidBackground: bg,
                      text: NSColor(hex: 0xF2F2F2), secondaryText: NSColor(hex: 0xA0A0A0), accent: accentColor,
                      selectedText: NSColor(hex: 0x141414), selectedSecondaryText: NSColor(hex: 0x5E5E5E),
                      match: matchColor, separator: NSColor(white: 1, alpha: 0.16),
                      placeholder: NSColor(hex: 0x5C5C5C), border: NSColor(white: 1, alpha: 0.16), keycapFill: .clear)
            : Palette(background: bg, solidBackground: bg,
                      text: NSColor(hex: 0x111111), secondaryText: NSColor(hex: 0x5E5E5E), accent: accentColor,
                      selectedText: NSColor(hex: 0xF5F5F5), selectedSecondaryText: NSColor(white: 0.96, alpha: 0.68),
                      match: matchColor, separator: NSColor(white: 0, alpha: 0.16),
                      placeholder: NSColor(hex: 0xA8A8A8), border: NSColor(white: 0, alpha: 0.16), keycapFill: .clear)
        super.init(id: id, palette: palette, isDark: dark)
    }

    override var searchHeight: CGFloat { 64 }
    override var footerHeight: CGFloat { 32 }
    override var cornerRadius: CGFloat { 14 }

    // MARK: - Type (Katagami Sans and Mono)

    private static func sans(_ size: CGFloat, _ weight: String) -> NSFont {
        BundledFonts.font("KatagamiSans-" + weight, size: size)
            ?? .systemFont(ofSize: size, weight: weight == "Regular" ? .regular : weight == "Medium" ? .medium : .semibold)
    }

    static func mono(_ size: CGFloat, bold: Bool = false) -> NSFont {
        BundledFonts.font(bold ? "KatagamiMono-SemiBold" : "KatagamiMono-Regular", size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: bold ? .semibold : .regular)
    }

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont { Self.sans(size, bold ? "SemiBold" : "Regular") }
    override var searchFont: NSFont { Self.sans(20, "Medium") }
    override func codeFont(_ size: CGFloat) -> NSFont { Self.mono(size - 1) }
    override var placeholder: String { "Buscar apps, archivos, ajustes o calcular…" }
    override var fieldEditNudge: CGFloat { 1 }
    override var placeholderNudge: CGFloat { 1 }

    // MARK: - Chrome

    private func paper(_ r: NSRect) {
        palette.solidBackground.setFill()
        r.fill()
        grain.setFill()
        r.fill()
    }

    override func drawBody(_ r: NSRect) { paper(r) }

    override var wellInsetX: CGFloat { 14 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (50, 14) }

    /// The search magnifier sits in a candy button, like the site's side bar.
    /// Rendered once per renderer into a bitmap (including its drop shadow) so redraws just blit it.
    private static let searchCandyPad: CGFloat = 10

    override func drawWell(_ r: NSRect) {
        let d: CGFloat = 36
        let pad = Self.searchCandyPad
        let origin = NSPoint(x: r.minX + 2 - pad, y: (r.midY - d / 2).rounded() - pad)
        searchCandyImage.draw(in: NSRect(origin: origin, size: searchCandyImage.size),
                              from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    override func drawFooter(_ r: NSRect) {
        paper(r)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: Self.mono(11), .foregroundColor: palette.secondaryText, .kern: -0.11]   // letter-spacing: -.01em
    }

    /// Key glyphs in the white `.mbtn.mini` pill.
    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.sans(10.5, "SemiBold"), .foregroundColor: NSColor(hex: 0x141414)]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(22, ceil(size.width) + 14)
        let rect = NSRect(x: p.x, y: p.y - 1, width: w, height: 18)
        Candy.pill(rect, active: false)
        Self.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        paper(r)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        // Sans, not mono: in a monospaced cell a lone "l" leaves gaps ("Cl aude").
        drawCentered(title, in: r, attributes: [.font: Self.sans(12, "Medium"), .foregroundColor: palette.text])
    }

    // MARK: - List

    /// The selected row is one of the site's pills.
    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        let inset: CGFloat = content.height > 40 ? 4 : 3
        Candy.pill(content.insetBy(dx: 8, dy: inset), active: !isDark)
    }

    override func drawGridSelection(in cell: NSRect, row: Int) {
        Candy.pill(cell.insetBy(dx: 8, dy: 4), active: !isDark, radius: 18)
    }

    override func titleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.sans(size, "Medium"), .foregroundColor: selected ? palette.selectedText : palette.text]
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        if !selected, customAccent != nil {
            return [.font: Self.sans(size, "Bold"), .foregroundColor: palette.match,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: palette.match.withAlphaComponent(0.6)]
        }
        return [.font: Self.sans(size, "Bold"), .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: (selected ? palette.selectedText : palette.text).withAlphaComponent(0.6)]
    }

    override func subtitleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.sans(size, "Regular"), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
    }

    override func shortcutAttributes(selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.mono(10.5), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
    }

    /// Kind labels in the mono type the site uses for small data.
    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(10.5), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
        let t = text.lowercased() as NSString
        let size = t.size(withAttributes: attrs)
        t.draw(at: NSPoint(x: rightX - size.width, y: midY - size.height / 2), withAttributes: attrs)
        return ceil(size.width)
    }

    override func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let track = NSRect(x: bounds.maxX - 8, y: 6, width: 4, height: bounds.height - 12)
        let th = max(20, track.height * fraction)
        let thumb = NSRect(x: track.minX, y: track.minY + (track.height - th) * position, width: track.width, height: th)
        palette.text.withAlphaComponent(0.3).setFill()
        NSBezierPath(roundedRect: thumb, xRadius: 2, yRadius: 2).fill()
    }

    // MARK: - Section headers

    /// Section labels in the mono type the site uses for small data.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        if !isFirst { drawSectionHairline(in: rect) }
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(10), .foregroundColor: palette.secondaryText, .kern: 0.8]
        Self.drawSectionLabel(title.uppercased(), in: rect, x: rect.minX + 16, attributes: attrs)
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        Candy.button(r.insetBy(dx: 2, dy: 2), color: Candy.color(color), symbol: symbol)
    }
}
