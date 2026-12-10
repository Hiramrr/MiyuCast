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

    private static let barGradient = Aqua.gradient([(0x3C3C3C, 0), (0x2A2A2A, 1)])

    private func drawBar(_ tb: NSRect, title: String) {
        Self.barGradient.draw(in: tb, angle: 90)
        drawCentered(title, in: NSRect(x: tb.minX + 20, y: tb.minY, width: tb.width - 40, height: tb.height),
                     attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor(hex: 0xB8B8B8)])
        NSColor.black.setFill(); NSRect(x: tb.minX, y: tb.maxY - 1, width: tb.width, height: 1).fill()
    }

    override func drawBody(_ r: NSRect) {
        Self.screen.setFill(); r.fill()
        // scanlines (batched in one CGContext.fill call)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        var rects: [CGRect] = []
        rects.reserveCapacity(Int(r.height / 3) + 2)
        var y = (r.minY / 3).rounded(.down) * 3
        while y < r.maxY {
            let line = NSRect(x: r.minX, y: max(y, r.minY), width: r.width, height: 1).intersection(r)
            if !line.isEmpty { rects.append(line) }
            y += 3
        }
        guard !rects.isEmpty else { return }
        phosphor.withAlphaComponent(0.035).setFill()
        ctx.fill(rects)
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
        let text = "[\(glyph)]"
        let attrs: [NSAttributedString.Key: Any] = [.font: font(11.5, bold: true), .foregroundColor: phosphor]
        Self.drawBaselineCentered(text, atX: p.x, midY: p.y + 8, attributes: attrs)
        return ceil((text as NSString).size(withAttributes: attrs).width)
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

    // MARK: - Section headers and status

    /// A shell comment trailed by a dashed rule: `# agentes · t3 code - - - -`.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(11.5), .foregroundColor: palette.secondaryText, .shadow: glow]
        let end = Self.drawSectionLabel("# " + title.lowercased(), in: rect, x: rect.minX + 16, attributes: attrs)
        Self.drawSectionRule(in: rect, fromX: end + 8, color: palette.separator, dash: [3, 3])
    }

    /// A lit character cell in the status hue, glowing like the phosphor; inverse-video rows
    /// get a screen-black frame around it.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY)
        if selected {
            Self.screen.setFill(); rect.insetBy(dx: -1, dy: -1).fill()
            color.setFill(); rect.fill()
        } else {
            Self.fillGlowing(NSBezierPath(rect: rect), color: color, blur: 3, alpha: 0.6)
        }
        return rect.width
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 4.5, dy: 4.5)
        phosphor.withAlphaComponent(0.7).setStroke()
        let p = NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3)
        p.lineWidth = 1
        p.stroke()
        SymbolImage.draw(symbol, pointSize: box.height * 0.5, color: phosphor, at: NSPoint(x: box.midX, y: box.midY))
    }
}
