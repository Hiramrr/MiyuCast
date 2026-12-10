import AppKit
import MiyuCore

/// Architectural cyanotype / Prussian-blue blueprint theme: drafting grid, chalk-white ink,
/// sky-cyan technical captions, yellow drafting-pencil match highlights, inverted paper selection
/// block and wireframe command icons.
final class CianotipoRenderer: ThemeRenderer {
    private static let blueprint = NSColor(hex: 0x102A47)
    private static let headerFill = NSColor(hex: 0x0C223B)
    private static let ink = NSColor(hex: 0xF2F7FC)
    private static let cyanInk = NSColor(hex: 0xA4C7E8)
    private static let defaultPencilGold = NSColor(hex: 0xFFE082)
    private static let defaultInvertedPaper = NSColor(hex: 0xE8F3FF)
    private static let invertedInk = NSColor(hex: 0x0B2038)
    private static let invertedSec = NSColor(hex: 0x26496E)
    private static let keycapBg = NSColor(hex: 0x1A3B60)
    private static let ruleLine = NSColor(hex: 0x6AA2D6, alpha: 0.42)
    private static let minorGrid = NSColor(white: 1, alpha: 0.045)
    private static let majorGrid = NSColor(white: 1, alpha: 0.095)

    let pencilAccent: NSColor
    let selectionPaper: NSColor

    private static var monoCache: [Int: NSFont] = [:]

    init(accent: NSColor? = nil) {
        if let custom = accent {
            self.pencilAccent = Palettes.contrastingMatch(custom, on: Self.blueprint, minRatio: 5.0)
            self.selectionPaper = custom.blended(withFraction: 0.78, of: .white) ?? Self.defaultInvertedPaper
        } else {
            self.pencilAccent = Self.defaultPencilGold
            self.selectionPaper = Self.defaultInvertedPaper
        }
        super.init(id: .cianotipo, palette: Palette(
            background: Self.blueprint,
            solidBackground: Self.blueprint,
            text: Self.ink,
            secondaryText: Self.cyanInk,
            accent: selectionPaper,
            selectedText: Self.invertedInk,
            selectedSecondaryText: Self.invertedSec,
            match: pencilAccent,
            separator: Self.ruleLine,
            placeholder: NSColor(hex: 0x7CA7D1),
            border: NSColor(hex: 0x5B8EC2),
            keycapFill: Self.keycapBg
        ), isDark: true)
    }

    override var titleBarHeight: CGFloat { 22 }
    override var searchHeight: CGFloat { 58 }
    override var footerHeight: CGFloat { 30 }
    override var cornerRadius: CGFloat { 6 }

    // MARK: - Type

    private static func mono(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded()) * 2 + (bold ? 1 : 0)
        if let f = monoCache[key] { return f }
        let f = NSFont(name: bold ? "Menlo-Bold" : "Menlo-Regular", size: size)
            ?? .monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
        monoCache[key] = f
        return f
    }

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont { Self.mono(size - 0.5, bold: bold) }
    override var searchFont: NSFont { Self.mono(18) }
    override var caret: NSColor { pencilAccent }
    override var fieldDrawNudge: CGFloat { 0.5 }
    override var fieldEditNudge: CGFloat { 0.5 }
    override var placeholderNudge: CGFloat { 0.5 }

    // MARK: - Chrome

    private func drawDraftingGrid(_ r: NSRect) {
        Self.blueprint.setFill()
        r.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        var minor: [CGRect] = []
        var major: [CGRect] = []
        let step: CGFloat = 16
        let majorStep: CGFloat = 64

        var x = (r.minX / step).rounded(.down) * step
        while x < r.maxX {
            let line = NSRect(x: x, y: r.minY, width: 1, height: r.height).intersection(r)
            if !line.isEmpty {
                if Int(x.rounded()) % Int(majorStep) == 0 { major.append(line) } else { minor.append(line) }
            }
            x += step
        }
        var y = (r.minY / step).rounded(.down) * step
        while y < r.maxY {
            let line = NSRect(x: r.minX, y: y, width: r.width, height: 1).intersection(r)
            if !line.isEmpty {
                if Int(y.rounded()) % Int(majorStep) == 0 { major.append(line) } else { minor.append(line) }
            }
            y += step
        }
        if !minor.isEmpty { Self.minorGrid.setFill(); ctx.fill(minor) }
        if !major.isEmpty { Self.majorGrid.setFill(); ctx.fill(major) }
    }

    private func drawHeaderBar(_ r: NSRect, left: String, right: String) {
        Self.headerFill.setFill()
        r.fill()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Self.mono(10, bold: true),
            .foregroundColor: Self.cyanInk,
            .kern: 0.9,
        ]
        let ls = (left as NSString).size(withAttributes: attrs)
        (left as NSString).draw(at: NSPoint(x: r.minX + 12, y: r.midY - ls.height / 2), withAttributes: attrs)
        let rs = (right as NSString).size(withAttributes: attrs)
        (right as NSString).draw(at: NSPoint(x: r.maxX - rs.width - 12, y: r.midY - rs.height / 2), withAttributes: attrs)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
    }

    override func drawTitleBar(_ tb: NSRect) {
        drawHeaderBar(tb, left: "DWG · MIYUCAST", right: "ESC 1:1")
    }

    override func drawBody(_ r: NSRect) { drawDraftingGrid(r) }

    override var wellInsetX: CGFloat { 14 }
    override var wellHeight: CGFloat { 38 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (38, 14) }

    override func drawWell(_ r: NSRect) {
        // Subtle technical frame with corner registration ticks
        NSColor(hex: 0x0B213A, alpha: 0.55).setFill()
        NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3).fill()

        let box = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 2.5, yRadius: 2.5)
        Self.cyanInk.withAlphaComponent(0.45).setStroke()
        box.lineWidth = 1
        box.stroke()

        // Crisp bright corner registration L-ticks
        let tick: CGFloat = 6
        let ticks = NSBezierPath()
        ticks.lineWidth = 1.5
        // top-left
        ticks.move(to: NSPoint(x: r.minX + 0.5, y: r.minY + tick))
        ticks.line(to: NSPoint(x: r.minX + 0.5, y: r.minY + 0.5))
        ticks.line(to: NSPoint(x: r.minX + tick, y: r.minY + 0.5))
        // top-right
        ticks.move(to: NSPoint(x: r.maxX - tick, y: r.minY + 0.5))
        ticks.line(to: NSPoint(x: r.maxX - 0.5, y: r.minY + 0.5))
        ticks.line(to: NSPoint(x: r.maxX - 0.5, y: r.minY + tick))
        // bottom-left
        ticks.move(to: NSPoint(x: r.minX + 0.5, y: r.maxY - tick))
        ticks.line(to: NSPoint(x: r.minX + 0.5, y: r.maxY - 0.5))
        ticks.line(to: NSPoint(x: r.minX + tick, y: r.maxY - 0.5))
        // bottom-right
        ticks.move(to: NSPoint(x: r.maxX - tick, y: r.maxY - 0.5))
        ticks.line(to: NSPoint(x: r.maxX - 0.5, y: r.maxY - 0.5))
        ticks.line(to: NSPoint(x: r.maxX - 0.5, y: r.maxY - tick))
        Self.ink.setStroke()
        ticks.stroke()

        SymbolImage.draw("magnifyingglass", pointSize: 15, color: pencilAccent, weight: .bold,
                         at: NSPoint(x: r.minX + 19, y: r.midY))
    }

    override func drawFooter(_ r: NSRect) {
        Self.headerFill.setFill()
        r.fill()
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: Self.mono(10.5), .foregroundColor: Self.cyanInk]
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(10, bold: true), .foregroundColor: Self.ink]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(20, ceil(size.width) + 10)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 2.5, yRadius: 2.5)
        Self.keycapBg.setFill()
        path.fill()
        Self.cyanInk.withAlphaComponent(0.65).setStroke()
        path.lineWidth = 1
        path.stroke()
        Self.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        Self.headerFill.setFill()
        r.fill()
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        drawCentered(title.uppercased(), in: r, attributes: [.font: Self.mono(10.5, bold: true), .foregroundColor: Self.ink])
    }

    // MARK: - List

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        let box = content.insetBy(dx: 10, dy: 2)
        selectionPaper.setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        if selected {
            return [
                .font: font(size, bold: true),
                .foregroundColor: Self.invertedInk,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: Self.invertedInk,
            ]
        }
        return [
            .font: font(size, bold: true),
            .foregroundColor: pencilAccent,
        ]
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let fg = selected ? Self.invertedInk : Self.cyanInk
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(9.5, bold: true), .foregroundColor: fg]
        let label = text.uppercased() as NSString
        let size = label.size(withAttributes: attrs)
        let w = ceil(size.width) + 12
        let rect = NSRect(x: rightX - w, y: midY - 8, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 2.5, yRadius: 2.5)
        (selected ? Self.invertedInk.withAlphaComponent(0.1) : Self.keycapBg.withAlphaComponent(0.7)).setFill()
        path.fill()
        (selected ? Self.invertedSec.withAlphaComponent(0.55) : Self.cyanInk.withAlphaComponent(0.5)).setStroke()
        path.lineWidth = 0.9
        path.stroke()
        Self.drawOptical(text.uppercased(), in: rect, attributes: attrs)
        return w
    }

    override func drawRunningDot(rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let d: CGFloat = 5
        let rect = NSRect(x: rightX - d, y: (midY - d / 2).rounded(), width: d, height: d)
        (selected ? Self.invertedInk : pencilAccent).setFill()
        NSBezierPath(ovalIn: rect).fill()
        return d
    }

    override func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let track = NSRect(x: bounds.maxX - 8, y: 6, width: 4, height: bounds.height - 12)
        Self.cyanInk.withAlphaComponent(0.18).setFill()
        track.fill()
        let th = max(20, track.height * fraction)
        let thumb = NSRect(x: track.minX, y: track.minY + (track.height - th) * position, width: track.width, height: th)
        Self.cyanInk.withAlphaComponent(0.8).setFill()
        thumb.fill()
    }

    // MARK: - Section headers and status

    /// A drawing-sheet caption: bold mono capitals and a dashed dimension line ending in a tick.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [.font: Self.mono(9.5, bold: true), .foregroundColor: Self.cyanInk, .kern: 1]
        let end = Self.drawSectionLabel(title.uppercased(), in: rect, x: rect.minX + 16, attributes: attrs)
        guard rect.maxX - 16 - (end + 8) > 8 else { return }
        Self.drawSectionRule(in: rect, fromX: end + 8, color: palette.separator, dash: [4, 2])
        palette.separator.setFill()
        NSRect(x: rect.maxX - 17, y: (rect.midY + 1).rounded(.down) - 3, width: 1, height: 7).fill()
    }

    /// A drafted circle: the status hue inside a fine compass ring.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX - 2, midY: midY)
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
        let ring = NSBezierPath(ovalIn: rect.insetBy(dx: -1.5, dy: -1.5))
        (selected ? Self.invertedInk : Self.ink.withAlphaComponent(0.55)).setStroke()
        ring.lineWidth = 0.75
        ring.stroke()
        return rect.width + 4
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 4, dy: 4)
        let path = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 3.5, yRadius: 3.5)
        Self.keycapBg.withAlphaComponent(0.85).setFill()
        path.fill()
        Self.cyanInk.withAlphaComponent(0.75).setStroke()
        path.lineWidth = 1
        path.stroke()
        SymbolImage.draw(symbol, pointSize: box.height * 0.48, color: Self.ink, weight: .semibold,
                         at: NSPoint(x: box.midX, y: box.midY))
    }
}
