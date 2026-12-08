import AppKit
import MiyuCore

/// hiram's site («archivo»): soft white or soft black paper with grain, Katagami type, candy
/// buttons for commands and the search, and the site's glossy pill as the selection (black
/// `.mbtn.is-active` on light paper, white `.mbtn` on dark). Light, dark, or following the system.
final class ArchivoRenderer: ThemeRenderer {
    private let grain: NSColor
    private static let searchCandy = NSColor(hex: 0x28C6FF)

    init(id: ThemeID, dark: Bool) {
        grain = Candy.grain(alpha: dark ? 0.04 : 0.05)
        let palette = dark
            ? Palette(background: NSColor(hex: 0x0E0E0E), solidBackground: NSColor(hex: 0x0E0E0E),
                      text: NSColor(hex: 0xF2F2F2), secondaryText: NSColor(hex: 0xA0A0A0), accent: NSColor(hex: 0xF2F2F2),
                      selectedText: NSColor(hex: 0x141414), selectedSecondaryText: NSColor(hex: 0x5E5E5E),
                      match: NSColor(hex: 0xF2F2F2), separator: NSColor(white: 1, alpha: 0.16),
                      placeholder: NSColor(hex: 0x5C5C5C), border: NSColor(white: 1, alpha: 0.16), keycapFill: .clear)
            : Palette(background: NSColor(hex: 0xFAFAF9), solidBackground: NSColor(hex: 0xFAFAF9),
                      text: NSColor(hex: 0x111111), secondaryText: NSColor(hex: 0x5E5E5E), accent: NSColor(hex: 0x111111),
                      selectedText: NSColor(hex: 0xF5F5F5), selectedSecondaryText: NSColor(white: 0.96, alpha: 0.68),
                      match: NSColor(hex: 0x111111), separator: NSColor(white: 0, alpha: 0.16),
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

    /// The search magnifier sits in a blue candy, like the site's side bar.
    override func drawWell(_ r: NSRect) {
        let d: CGFloat = 36
        Candy.button(NSRect(x: r.minX + 2, y: (r.midY - d / 2).rounded(), width: d, height: d),
                     color: Self.searchCandy, symbol: "magnifyingglass", symbolScale: 0.42)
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
        (glyph as NSString).draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
        return w
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        paper(r)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        drawCentered(title, in: r, attributes: [.font: Self.mono(11.5), .foregroundColor: palette.text])
    }

    // MARK: - List

    /// The selected row is one of the site's pills.
    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        let inset: CGFloat = content.height > 40 ? 4 : 3
        Candy.pill(content.insetBy(dx: 8, dy: inset), active: !isDark)
    }

    override func titleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.sans(size, "Medium"), .foregroundColor: selected ? palette.selectedText : palette.text]
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Self.sans(size, "Bold"), .underlineStyle: NSUnderlineStyle.single.rawValue,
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

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        Candy.button(r.insetBy(dx: 2, dy: 2), color: Candy.color(color), symbol: symbol)
    }
}
