import AppKit
import MiyuCore

/// Mac OS X 10.0–10.4 "Aqua": brushed metal bars, pinstripes, lickable gel selection and
/// glossy orbs. Also its Graphite variant (the grey appearance Apple offered from 10.1).
final class AquaRenderer: ThemeRenderer {
    struct Gel {
        let main: NSGradient
        let side: NSGradient          // scroller thumb (horizontal gradient)
        let border: NSColor
        let thumbBorder: NSColor
        let highlight: NSColor        // matched letters, caret
        let selectionShadow: NSColor  // shadow under selected text
        let commandColor: OrbColor?   // nil keeps each command's own color
        let selectedText: NSColor
        let selectedSecondaryText: NSColor

        /// Builds a glossy Aqua gel from any chosen accent color.
        static func tinted(_ base: NSColor) -> Gel {
            let c = base.usingColorSpace(.sRGB) ?? base
            let top = c.blended(withFraction: 0.42, of: .white) ?? c
            let upper = c.blended(withFraction: 0.14, of: .white) ?? c
            let mid = c.blended(withFraction: 0.16, of: .black) ?? c
            let lower = c.blended(withFraction: 0.12, of: .white) ?? c
            let glow = c.blended(withFraction: 0.52, of: .white) ?? c
            let border = c.blended(withFraction: 0.36, of: .black) ?? c
            let thumbBorder = c.blended(withFraction: 0.30, of: .black) ?? c
            let main = NSGradient(colors: [top, upper, mid, lower, glow], atLocations: [0, 0.48, 0.52, 0.85, 1], colorSpace: .sRGB)!
            let side = NSGradient(colors: [mid, upper, glow, lower], atLocations: [0, 0.35, 0.5, 1], colorSpace: .sRGB)!
            let highlight = Palettes.contrastingMatch(c, on: NSColor(hex: 0xEFEFEF), minRatio: 4.5)
            let ink = Palettes.readable(on: mid)
            let shadow = ink.primary == .white
                ? (c.blended(withFraction: 0.65, of: .black) ?? .black).withAlphaComponent(0.70)
                : NSColor(white: 1, alpha: 0.45)
            return Gel(main: main, side: side, border: border, thumbBorder: thumbBorder,
                       highlight: highlight, selectionShadow: shadow, commandColor: nil,
                       selectedText: ink.primary, selectedSecondaryText: ink.secondary)
        }
    }

    static let blue = Gel(main: Aqua.blueGel, side: Aqua.blueGelSide, border: NSColor(hex: 0x1F4FA3),
                          thumbBorder: NSColor(hex: 0x2457AE), highlight: Aqua.highlightBlue,
                          selectionShadow: NSColor(hex: 0x0A2559, alpha: 0.75), commandColor: nil,
                          selectedText: .white, selectedSecondaryText: NSColor(white: 1, alpha: 0.9))

    static let graphite = Gel(
        main: Aqua.gradient([(0xC3CAD3, 0), (0x9DA6B2, 0.48), (0x7E8896, 0.52), (0x9AA4B0, 0.85), (0xCDD4DC, 1)]),
        side: Aqua.gradient([(0x7E8896, 0), (0xB4BCC6, 0.35), (0xC6CDD5, 0.5), (0x96A0AC, 1)]),
        border: NSColor(hex: 0x56606C), thumbBorder: NSColor(hex: 0x5E6874), highlight: NSColor(hex: 0x4E5A6B),
        selectionShadow: NSColor(hex: 0x2A313A, alpha: 0.75), commandColor: .graphite,
        selectedText: .white, selectedSecondaryText: NSColor(white: 1, alpha: 0.9))

    let gel: Gel
    private let selShadow: NSShadow

    init(id: ThemeID, gel: Gel) {
        self.gel = gel
        let s = NSShadow()
        s.shadowColor = gel.selectionShadow
        s.shadowOffset = NSSize(width: 0, height: -1)
        s.shadowBlurRadius = 1.5
        selShadow = s
        super.init(id: id, palette: Palette(
            background: NSColor(hex: 0xEFEFEF), solidBackground: NSColor(hex: 0xEFEFEF),
            text: NSColor(hex: 0x1C1C1C), secondaryText: NSColor(hex: 0x808080), accent: gel.highlight,
            selectedText: gel.selectedText, selectedSecondaryText: gel.selectedSecondaryText, match: gel.highlight,
            separator: NSColor(hex: 0x9A9A9A), placeholder: NSColor(hex: 0xA2A2A2),
            border: NSColor(white: 0.25, alpha: 0.55), keycapFill: .white), isDark: false)
    }

    override var listIsOpaque: Bool { true }
    override var titleBarHeight: CGFloat { 26 }
    override var searchHeight: CGFloat { 62 }
    override var cornerRadius: CGFloat { 11 }

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont { Aqua.font(size, bold: bold) }
    override var searchFont: NSFont { Aqua.font(19) }
    override var fieldText: NSColor { NSColor(hex: 0x161616) }
    // Lucida Grande's tall line box sits glyphs high, and the field editor adds its own 4.5 pt offset.
    override var fieldDrawNudge: CGFloat { 8 }
    override var fieldEditNudge: CGFloat { 3.5 }
    override var placeholderNudge: CGFloat { 3.5 }

    // MARK: - Chrome

    override func drawTitleBar(_ tb: NSRect) {
        Aqua.metal.draw(in: tb, angle: 90)
        NSColor(white: 1, alpha: 0.9).setFill(); NSRect(x: 0, y: 0, width: tb.width, height: 1).fill()
        let title: [NSAttributedString.Key: Any] = [.font: Aqua.font(13), .foregroundColor: NSColor(hex: 0x2B2B2B), .shadow: Aqua.defaultEngraved]
        let ts = ("MiyuCast" as NSString).size(withAttributes: title)
        ("MiyuCast" as NSString).draw(at: NSPoint(x: tb.midX - ts.width / 2, y: (tb.height - ts.height) / 2), withAttributes: title)
        NSColor(hex: 0x8A8A8A).setFill(); NSRect(x: 0, y: tb.maxY - 1, width: tb.width, height: 1).fill()
    }

    override func drawBody(_ r: NSRect) { Aqua.pinstripes(r) }

    override var wellInsetX: CGFloat { 16 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (38, 14) }

    override func drawWell(_ r: NSRect) {
        let rad = r.height / 2
        // engraved white lip under the well
        NSColor(white: 1, alpha: 0.85).setFill()
        NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: 1), xRadius: rad, yRadius: rad).fill()
        let outer = NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad)
        Aqua.wellOuterGradient.draw(in: outer, angle: 90)
        let inner = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: rad - 1, yRadius: rad - 1)
        NSColor.white.setFill(); inner.fill()
        // inner top shadow
        NSGraphicsContext.saveGraphicsState()
        inner.addClip()
        Aqua.wellInnerShadow.draw(in: NSRect(x: r.minX, y: r.minY + 1, width: r.width, height: 5), angle: 90)
        NSGraphicsContext.restoreGraphicsState()
        // magnifier
        let c = NSPoint(x: r.minX + 21, y: r.midY + 0.75)
        let lens = NSBezierPath(ovalIn: NSRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12))
        lens.lineWidth = 2
        NSColor(hex: 0x6B6B6B).setStroke()
        lens.stroke()
        let handle = NSBezierPath()
        handle.move(to: NSPoint(x: c.x + 4.3, y: c.y + 4.3))
        handle.line(to: NSPoint(x: c.x + 9, y: c.y + 9))
        handle.lineWidth = 3
        handle.lineCapStyle = .round
        handle.stroke()
    }

    override func drawFooter(_ fr: NSRect) {
        Aqua.footerMetal.draw(in: fr, angle: 90)
        NSColor(hex: 0x8E8E8E).setFill(); NSRect(x: 0, y: fr.minY, width: fr.width, height: 1).fill()
        NSColor(white: 1, alpha: 0.7).setFill(); NSRect(x: 0, y: fr.minY + 1, width: fr.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: Aqua.font(10.5), .foregroundColor: NSColor(hex: 0x3D3D3D), .shadow: Aqua.defaultEngraved]
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat { Aqua.keycap(glyph, at: p) }

    override func drawPanelHeader(_ tb: NSRect, title: String) {
        Aqua.metal.draw(in: tb, angle: 90)
        NSColor(white: 1, alpha: 0.9).setFill(); NSRect(x: 0, y: 0, width: tb.width, height: 1).fill()
        NSColor(hex: 0x8A8A8A).setFill(); NSRect(x: 0, y: tb.maxY - 1, width: tb.width, height: 1).fill()
        let ta: [NSAttributedString.Key: Any] = [.font: Aqua.font(11.5), .foregroundColor: NSColor(hex: 0x2B2B2B),
                                                 .shadow: Aqua.defaultEngraved]
        drawCentered(title, in: tb, attributes: ta)
    }

    // MARK: - List

    override func drawListEdge(width w: CGFloat) {
        // dark line + soft inner shadow, like an Aqua scroll view
        NSColor(hex: 0x9A9A9A).setFill(); NSRect(x: 0, y: 0, width: w, height: 1).fill()
        Aqua.listEdgeShadow.draw(in: NSRect(x: 0, y: 1, width: w, height: 4), angle: 90)
    }

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        (index % 2 == 0 ? NSColor.white : Aqua.rowStripe).setFill()
        full.fill()
        if selected { Aqua.gel(content.insetBy(dx: 6, dy: 3), radius: 9, gradient: gel.main, border: gel.border) }
    }

    override func titleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [.font: Aqua.font(size), .foregroundColor: selected ? gel.selectedText : NSColor(hex: 0x1C1C1C)]
        if selected { a[.shadow] = selShadow }
        return a
    }

    override func subtitleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [.font: Aqua.font(size), .foregroundColor: selected ? gel.selectedSecondaryText : NSColor(hex: 0x808080)]
        if selected { a[.shadow] = selShadow }
        return a
    }

    override func shortcutAttributes(selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: Aqua.font(10.5), .foregroundColor: selected ? gel.selectedSecondaryText : NSColor(hex: 0x9A9A9A)]
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        Aqua.capsule(text, rightX: rightX, midY: midY, selected: selected)
    }

    override var scrollerReserve: CGFloat { 16 }

    /// Classic Aqua scroller: pinstriped track with a gel thumb.
    override func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let x = bounds.maxX - 15
        let track = NSRect(x: x, y: 4, width: 11, height: bounds.height - 8)
        let tp = NSBezierPath(roundedRect: track, xRadius: 5.5, yRadius: 5.5)
        Aqua.scrollerTrackGradient.draw(in: tp, angle: 0)
        NSColor(hex: 0xA8A8A8).setStroke(); tp.lineWidth = 0.8; tp.stroke()
        let th = max(24, track.height * fraction)
        let ty = track.minY + (track.height - th) * position
        let thumb = NSRect(x: x + 0.5, y: ty, width: 10, height: th)
        let p = NSBezierPath(roundedRect: thumb, xRadius: 5, yRadius: 5)
        gel.side.draw(in: p, angle: 0)
        Aqua.gloss.draw(in: NSBezierPath(roundedRect: NSRect(x: thumb.minX + 2, y: thumb.minY + 3, width: 3.5, height: thumb.height - 6), xRadius: 1.75, yRadius: 1.75), angle: 0)
        gel.thumbBorder.setStroke(); p.lineWidth = 0.8; p.stroke()
    }

    // MARK: - Section headers and status

    private static let sectionBand = Aqua.gradient([(0xFBFBFB, 0), (0xEDEDED, 0.5), (0xE2E2E2, 0.51), (0xEAEAEA, 1)])

    /// A list column header: a light glossy band (it paints its own background, the list is
    /// opaque) with an engraved Lucida Grande label.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        Self.sectionBand.draw(in: rect, angle: 90)
        if !isFirst { NSColor(hex: 0x9A9A9A).setFill(); NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill() }
        NSColor(hex: 0xB8B8B8).setFill()
        NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        let attrs: [NSAttributedString.Key: Any] = [.font: Aqua.font(10, bold: true), .foregroundColor: NSColor(hex: 0x4C4C4C),
                                                    .kern: 0.4, .shadow: Aqua.defaultEngraved]
        Self.drawSectionLabel(title.uppercased(), in: rect, x: rect.minX + 16, attributes: attrs)
    }

    /// A tiny gel bead: the status hue with a glossy cap and a darker rim.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY).insetBy(dx: -0.5, dy: -0.5)
        if selected { NSColor.white.setFill(); NSBezierPath(ovalIn: rect.insetBy(dx: -1, dy: -1)).fill() }
        let bead = NSBezierPath(ovalIn: rect)
        if let top = color.blended(withFraction: 0.35, of: .white), let g = NSGradient(starting: top, ending: color) {
            g.draw(in: bead, angle: 90)
        } else {
            color.setFill(); bead.fill()
        }
        Aqua.gloss.draw(in: NSBezierPath(ovalIn: NSRect(x: rect.minX + 1.5, y: rect.minY + 0.7, width: rect.width - 3, height: rect.height * 0.45)), angle: 90)
        (color.blended(withFraction: 0.4, of: .black) ?? color).setStroke()
        bead.lineWidth = 0.6
        bead.stroke()
        return rect.width
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        Aqua.orb(r.insetBy(dx: 2, dy: 2), gel.commandColor ?? color)
        Aqua.symbol(symbol, in: r.insetBy(dx: 2, dy: 2), scale: 0.44)
    }
}
