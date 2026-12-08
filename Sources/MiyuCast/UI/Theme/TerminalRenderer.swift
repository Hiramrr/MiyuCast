import AppKit
import MiyuCore

/// A phosphor CRT terminal: monospaced type, a prompt instead of the magnifier, inverse-video
/// selection, faint scanlines and a slight glow. The phosphor color follows the accent.
final class TerminalRenderer: ThemeRenderer {
    let phosphor: NSColor
    private let glow: NSShadow

    static let screen = NSColor(hex: 0x0A0D0B)

    init(phosphor: NSColor) {
        self.phosphor = phosphor
        let g = NSShadow()
        g.shadowColor = phosphor.withAlphaComponent(0.55)
        g.shadowOffset = .zero
        g.shadowBlurRadius = 3
        glow = g
        super.init(id: .terminal, palette: Palette(
            background: Self.screen, solidBackground: Self.screen, text: phosphor,
            secondaryText: phosphor.withAlphaComponent(0.55), accent: phosphor, selectedText: Self.screen,
            selectedSecondaryText: Self.screen.withAlphaComponent(0.7), match: phosphor.blended(withFraction: 0.6, of: .white)!,
            separator: phosphor.withAlphaComponent(0.25), placeholder: phosphor.withAlphaComponent(0.38),
            border: NSColor(hex: 0x4A4A4A), keycapFill: .clear), isDark: true)
    }

    override var titleBarHeight: CGFloat { 24 }
    override var searchHeight: CGFloat { 54 }
    override var footerHeight: CGFloat { 28 }
    override var cornerRadius: CGFloat { 10 }

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        .monospacedSystemFont(ofSize: size - 1, weight: bold ? .bold : .regular)
    }

    override var searchFont: NSFont { font(19) }
    override var placeholder: String { "buscar apps, archivos, ajustes o calcular_" }
    override var fieldEditNudge: CGFloat { 0.5 }
    override var placeholderNudge: CGFloat { 0.5 }

    // MARK: - Chrome

    override func drawTitleBar(_ tb: NSRect) {
        drawBar(tb, title: "miyucast — zsh — 80×24")
    }

    private func drawBar(_ tb: NSRect, title: String) {
        Aqua.gradient([(0x3C3C3C, 0), (0x2A2A2A, 1)]).draw(in: tb, angle: 90)
        for (i, hex) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
            let c = NSRect(x: tb.minX + 10 + CGFloat(i) * 20, y: tb.midY - 6, width: 12, height: 12)
            NSColor(hex: UInt32(hex)).setFill()
            NSBezierPath(ovalIn: c).fill()
        }
        drawCentered(title, in: NSRect(x: tb.minX + 60, y: tb.minY, width: tb.width - 120, height: tb.height),
                     attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor(hex: 0xB8B8B8)])
        NSColor.black.setFill(); NSRect(x: tb.minX, y: tb.maxY - 1, width: tb.width, height: 1).fill()
    }

    override func drawBody(_ r: NSRect) {
        Self.screen.setFill(); r.fill()
        // scanlines
        phosphor.withAlphaComponent(0.035).setFill()
        var y = (r.minY / 3).rounded(.down) * 3
        while y < r.maxY {
            NSRect(x: r.minX, y: max(y, r.minY), width: r.width, height: 1).intersection(r).fill()
            y += 3
        }
    }

    override var fieldInsets: (left: CGFloat, right: CGFloat) { (34, 14) }

    override func drawWell(_ r: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(20, bold: true), .foregroundColor: phosphor, .shadow: glow]
        let s = ("❯" as NSString).size(withAttributes: attrs)
        ("❯" as NSString).draw(at: NSPoint(x: r.minX + 10, y: r.midY - s.height / 2), withAttributes: attrs)
    }

    override func drawFooter(_ fr: NSRect) {
        drawBody(fr)
        palette.separator.setFill(); NSRect(x: fr.minX, y: fr.minY, width: fr.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: font(11.5), .foregroundColor: palette.secondaryText]
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let text = "[\(glyph)]" as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: font(11.5, bold: true), .foregroundColor: phosphor]
        text.draw(at: NSPoint(x: p.x, y: p.y + 1), withAttributes: attrs)
        return ceil(text.size(withAttributes: attrs).width)
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        drawBar(r, title: title)
    }

    // MARK: - List

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        phosphor.setFill()
        content.insetBy(dx: 6, dy: 2).fill()
    }

    override func titleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [.font: font(size), .foregroundColor: selected ? Self.screen : phosphor]
        if !selected { a[.shadow] = glow }
        return a
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [.font: font(size, bold: true), .underlineStyle: NSUnderlineStyle.single.rawValue]
        if !selected { a[.foregroundColor] = palette.match }
        return a
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        super.drawBadge("[\(text.lowercased())]", rightX: rightX, midY: midY, selected: selected)
    }

    override func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let track = NSRect(x: bounds.maxX - 8, y: 4, width: 5, height: bounds.height - 8)
        palette.separator.setFill(); track.fill()
        let th = max(16, track.height * fraction)
        phosphor.setFill()
        NSRect(x: track.minX, y: track.minY + (track.height - th) * position, width: track.width, height: th).fill()
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 4.5, dy: 4.5)
        phosphor.withAlphaComponent(0.7).setStroke()
        let p = NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3)
        p.lineWidth = 1
        p.stroke()
        Self.drawSymbol(symbol, pointSize: box.height * 0.5, color: phosphor, at: NSPoint(x: box.midX, y: box.midY))
    }
}
