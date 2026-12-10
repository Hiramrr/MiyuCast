import AppKit
import MiyuCore

/// Mac OS 8/9 "Platinum": grey bevelled window, racing-stripe title bar, white inset list,
/// lavender highlight and Geneva type.
final class PlatinumRenderer: ThemeRenderer {
    static let face = NSColor(hex: 0xDDDDDD)
    static let shadowEdge = NSColor(hex: 0x888888)
    static let darkEdge = NSColor(hex: 0x555555)
    static let lavender = NSColor(hex: 0xCCCCFF)

    let highlightFill: NSColor
    private let thumbFill: NSColor
    private let gripColor: NSColor

    init(accent: NSColor? = nil) {
        if let custom = accent?.usingColorSpace(.sRGB) ?? accent {
            self.highlightFill = custom.blended(withFraction: 0.62, of: .white) ?? Self.lavender
            self.thumbFill = custom.blended(withFraction: 0.45, of: .white) ?? NSColor(hex: 0xAAAADD)
            self.gripColor = custom.blended(withFraction: 0.35, of: .black) ?? NSColor(hex: 0x6666AA)
        } else {
            self.highlightFill = Self.lavender
            self.thumbFill = NSColor(hex: 0xAAAADD)
            self.gripColor = NSColor(hex: 0x6666AA)
        }
        let ink = Palettes.readable(on: highlightFill)
        super.init(id: .platinum, palette: Palette(
            background: Self.face, solidBackground: Self.face, text: .black, secondaryText: NSColor(hex: 0x666666),
            accent: highlightFill, selectedText: ink.primary, selectedSecondaryText: ink.secondary,
            match: .black, separator: Self.darkEdge, placeholder: NSColor(hex: 0x8A8A8A),
            border: NSColor(hex: 0x444444), keycapFill: .white), isDark: false)
    }

    override var appearance: NSAppearance? { NSAppearance(named: .aqua) }
    override var listIsOpaque: Bool { true }
    override var titleBarHeight: CGFloat { 22 }
    override var searchHeight: CGFloat { 58 }
    override var footerHeight: CGFloat { 28 }
    override var cornerRadius: CGFloat { 0 }

    private static var fontCache: [Int: NSFont] = [:]
    private static let buttonNormalGradient = Aqua.gradient([(0xFAFAFA, 0), (0xC8C8C8, 1)])
    private static let buttonPressedGradient = Aqua.gradient([(0x9A9A9A, 0), (0xBDBDBD, 1)])

    override func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded())
        if let f = Self.fontCache[key] { return f }
        let f = NSFont(name: "Geneva", size: size) ?? .systemFont(ofSize: size)
        Self.fontCache[key] = f
        return f
    }
    /// Geneva has no bold face: a negative stroke thickens the glyphs like the System font did.
    private static let fakeBold: [NSAttributedString.Key: Any] = [.strokeWidth: -2.5]

    override var searchFont: NSFont { font(17) }
    override var caret: NSColor { .black }
    override var fieldEditNudge: CGFloat { 3.5 }
    override var fieldDrawNudge: CGFloat { 3.5 }
    override var placeholderNudge: CGFloat { 3.5 }

    // MARK: - Bevels

    /// Raised (light top-left, dark bottom-right) or sunken bevel inside `r`.
    static func bevel(_ r: NSRect, raised: Bool, width: CGFloat = 1) {
        let light = NSColor.white, dark = shadowEdge
        (raised ? light : dark).setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: width).fill()
        NSRect(x: r.minX, y: r.minY, width: width, height: r.height).fill()
        (raised ? dark : light).setFill()
        NSRect(x: r.minX, y: r.maxY - width, width: r.width, height: width).fill()
        NSRect(x: r.maxX - width, y: r.minY, width: width, height: r.height).fill()
    }

    // MARK: - Chrome

    override func drawTitleBar(_ tb: NSRect) {
        Self.face.setFill(); tb.fill()
        Self.bevel(tb, raised: true)
        // racing stripes
        for i in 0..<6 {
            let y = tb.minY + 5 + CGFloat(i) * 2
            (i % 2 == 0 ? NSColor.white : Self.shadowEdge).setFill()
            NSRect(x: tb.minX + 6, y: y, width: tb.width - 12, height: 1).fill()
        }
        // close box
        let box = NSRect(x: tb.minX + 10, y: tb.midY - 6, width: 12, height: 12)
        Self.face.setFill(); box.insetBy(dx: -2, dy: 0).fill()
        Self.bevel(box, raised: false)
        Self.bevel(box.insetBy(dx: 1, dy: 1), raised: true)
        // title on a plain plate
        var attrs: [NSAttributedString.Key: Any] = [.font: font(12), .foregroundColor: NSColor.black]
        attrs.merge(Self.fakeBold) { a, _ in a }
        let title = "MiyuCast" as NSString
        let s = title.size(withAttributes: attrs)
        let plate = NSRect(x: tb.midX - s.width / 2 - 8, y: tb.minY + 2, width: s.width + 16, height: tb.height - 4)
        Self.face.setFill(); plate.fill()
        title.draw(at: NSPoint(x: tb.midX - s.width / 2, y: tb.midY - s.height / 2), withAttributes: attrs)
        Self.darkEdge.setFill(); NSRect(x: tb.minX, y: tb.maxY - 1, width: tb.width, height: 1).fill()
    }

    override func drawBody(_ r: NSRect) {
        Self.face.setFill(); r.fill()
    }

    override var wellInsetX: CGFloat { 14 }
    override var wellHeight: CGFloat { 36 }
    override var fieldInsets: (left: CGFloat, right: CGFloat) { (34, 10) }

    override func drawWell(_ r: NSRect) {
        NSColor.white.setFill(); r.fill()
        Self.bevel(r.insetBy(dx: -1, dy: -1), raised: false)
        Self.darkEdge.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
        NSRect(x: r.minX, y: r.minY, width: 1, height: r.height).fill()
        SymbolImage.draw("magnifyingglass", pointSize: 15, color: .black, weight: .bold, at: NSPoint(x: r.minX + 17, y: r.midY))
    }

    override func drawFooter(_ fr: NSRect) {
        Self.face.setFill(); fr.fill()
        Self.darkEdge.setFill(); NSRect(x: fr.minX, y: fr.minY, width: fr.width, height: 1).fill()
        NSColor.white.setFill(); NSRect(x: fr.minX, y: fr.minY + 1, width: fr.width, height: 1).fill()
    }

    override var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: font(10.5), .foregroundColor: NSColor.black]
    }

    override func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10), .foregroundColor: NSColor.black]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(18, ceil(size.width) + 9)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        Self.drawButton(rect)
        Self.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    /// Platinum push button: rounded, light gradient, black outline.
    static func drawButton(_ rect: NSRect, pressed: Bool = false) {
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
        (pressed ? buttonPressedGradient : buttonNormalGradient).draw(in: path, angle: 90)
        NSColor(hex: 0x222222).setStroke(); path.lineWidth = 1; path.stroke()
    }

    override func drawBorder(_ r: NSRect) {
        NSColor(hex: 0x3A3A3A).setStroke()
        let p = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
        p.lineWidth = 1
        p.stroke()
    }

    override func drawPanelHeader(_ r: NSRect, title: String) {
        drawTitleBar(r)
        // drawTitleBar always writes "MiyuCast"; repaint the plate with the file name.
        var attrs: [NSAttributedString.Key: Any] = [.font: font(11), .foregroundColor: NSColor.black]
        attrs.merge(Self.fakeBold) { a, _ in a }
        let s = (title as NSString).size(withAttributes: attrs)
        let w = min(s.width, r.width - 80)
        Self.face.setFill()
        NSRect(x: r.midX - w / 2 - 8, y: r.minY + 2, width: w + 16, height: r.height - 4).fill()
        drawCentered(title, in: NSRect(x: r.midX - w / 2 - 12, y: r.minY, width: w + 24, height: r.height), attributes: attrs)
    }

    // MARK: - List

    override func drawListEdge(width w: CGFloat) {
        Self.darkEdge.setFill(); NSRect(x: 0, y: 0, width: w, height: 1).fill()
    }

    override func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        NSColor.white.setFill(); full.fill()
        if selected { highlightFill.setFill(); content.insetBy(dx: 4, dy: 1).fill() }
    }

    override func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        Self.fakeBold.merging([.underlineStyle: NSUnderlineStyle.single.rawValue]) { a, _ in a }
    }

    override func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(9.5), .foregroundColor: NSColor.black]
        let size = (text as NSString).size(withAttributes: attrs)
        let w = ceil(size.width) + 14
        let rect = NSRect(x: rightX - w, y: midY - 8, width: w, height: 16)
        Self.drawButton(rect, pressed: selected)
        Self.drawOptical(text, in: rect, attributes: attrs)
        return w
    }

    override var scrollerReserve: CGFloat { 16 }

    override func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let track = NSRect(x: bounds.maxX - 15, y: 1, width: 15, height: bounds.height - 1)
        NSColor(hex: 0xBBBBBB).setFill(); track.fill()
        Self.bevel(track, raised: false)
        let th = max(24, track.height * fraction)
        let thumb = NSRect(x: track.minX + 1, y: track.minY + (track.height - th) * position, width: track.width - 2, height: th)
        thumbFill.setFill(); thumb.fill()
        Self.bevel(thumb, raised: true)
        NSColor(hex: 0x222222).setStroke()
        NSBezierPath(rect: thumb.insetBy(dx: 0.5, dy: 0.5)).stroke()
        for i in -1...1 {   // grip
            let y = thumb.midY + CGFloat(i) * 3
            gripColor.setFill(); NSRect(x: thumb.minX + 3, y: y, width: thumb.width - 6, height: 1).fill()
            NSColor.white.setFill(); NSRect(x: thumb.minX + 3, y: y + 1, width: thumb.width - 6, height: 1).fill()
        }
    }

    // MARK: - Section headers and status

    /// A Mac OS 8 list-view column header: raised grey bevel band, Geneva, mixed case as given.
    override func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        var band = rect
        band.size.height -= 1
        if !isFirst {
            Self.darkEdge.setFill(); NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
            band.origin.y += 1
            band.size.height -= 1
        }
        Self.face.setFill(); band.fill()
        Self.bevel(band, raised: true)
        Self.darkEdge.setFill(); NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        let attrs = Self.fakeBold.merging([.font: font(10), .foregroundColor: NSColor.black]) { $1 }
        Self.drawSectionLabel(title, in: rect, x: rect.minX + 16, attributes: attrs)
    }

    /// A flat dot with the black outline every Platinum control has.
    override func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY)
        let p = NSBezierPath(ovalIn: rect.insetBy(dx: -0.5, dy: -0.5))
        color.setFill(); p.fill()
        NSColor(hex: 0x222222).setStroke(); p.lineWidth = 1; p.stroke()
        return rect.width
    }

    // MARK: - Icons

    override func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 4, dy: 4)
        NSColor(hex: 0x444444).setFill(); box.offsetBy(dx: 1, dy: 1).fill()   // drop shadow
        Self.face.setFill(); box.fill()
        Self.bevel(box, raised: true)
        NSColor.black.setStroke(); NSBezierPath(rect: box.insetBy(dx: 0.5, dy: 0.5)).stroke()
        SymbolImage.draw(symbol, pointSize: box.height * 0.5, color: NSColor(hex: color.colors.dark), weight: .bold,
                        at: NSPoint(x: box.midX, y: box.midY))
    }
}
