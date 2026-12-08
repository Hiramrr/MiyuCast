import AppKit
import MiyuCore

/// Colors of a theme. Renderers that draw their own chrome (Aqua, Platinum) use only some.
struct Palette {
    /// Window fill over the blur (translucent) and without blur (snapshots, preview window).
    var background: NSColor
    var solidBackground: NSColor
    var text: NSColor
    var secondaryText: NSColor
    /// Selection fill, caret and matched letters.
    var accent: NSColor
    var selectedText: NSColor
    var selectedSecondaryText: NSColor
    var match: NSColor
    var separator: NSColor
    var placeholder: NSColor
    var border: NSColor
    var keycapFill: NSColor
}

/// Draws the launcher in one look. The base class is the flat "modern" style driven by a
/// `Palette`; Aqua, Platinum and Terminal subclasses override the parts that differ.
/// All drawing assumes flipped views (y grows downwards).
class ThemeRenderer {
    let id: ThemeID
    let palette: Palette
    let isDark: Bool
    /// Identifies the theme + accent, so icons drawn by different themes do not share a cache entry.
    var cacheKey = ""

    init(id: ThemeID, palette: Palette, isDark: Bool) {
        self.id = id
        self.palette = palette
        self.isDark = isDark
    }

    // MARK: - Window

    /// Blur behind the window (modern themes), or nil for an opaque window.
    var blurMaterial: NSVisualEffectView.Material? { nil }
    var usesBlur: Bool { blurMaterial != nil && Appearance.allowsBlur }
    var appearance: NSAppearance? { NSAppearance(named: isDark ? .darkAqua : .aqua) }
    /// Rows paint their own background (so the list view can be opaque).
    var listIsOpaque: Bool { false }

    var titleBarHeight: CGFloat { 0 }
    var searchHeight: CGFloat { 60 }
    var footerHeight: CGFloat { 30 }
    var cornerRadius: CGFloat { 14 }

    // MARK: - Type

    func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    }

    var searchFont: NSFont { font(20) }
    var fieldText: NSColor { palette.text }
    var caret: NSColor { palette.accent }
    var placeholder: String { "Buscar apps, archivos, ajustes o calcular…" }
    /// Vertical nudges measured on rendered pixels so text sits centered in the search well:
    /// for the cell (placeholder drawing), the field editor (typed text) and the placeholder
    /// the root view draws.
    var fieldDrawNudge: CGFloat { 0 }
    var fieldEditNudge: CGFloat { 0 }
    var placeholderNudge: CGFloat { 0 }

    // MARK: - Chrome

    func drawTitleBar(_ r: NSRect) {}

    func drawBody(_ r: NSRect) {
        (usesBlur ? palette.background : palette.solidBackground).setFill()
        r.fill()
    }

    var wellInsetX: CGFloat { 12 }
    var wellHeight: CGFloat { 40 }
    /// Where the text field sits inside the well.
    var fieldInsets: (left: CGFloat, right: CGFloat) { (40, 14) }

    func wellRect(top: CGFloat, width: CGFloat) -> NSRect {
        NSRect(x: wellInsetX, y: top + ((searchHeight - wellHeight) / 2).rounded(.down), width: width - 2 * wellInsetX, height: wellHeight)
    }

    func drawWell(_ r: NSRect) {
        Self.drawSymbol("magnifyingglass", pointSize: 17, color: palette.secondaryText, at: NSPoint(x: r.minX + 20, y: r.midY))
    }

    func drawFooter(_ r: NSRect) {
        (usesBlur ? palette.background : palette.solidBackground).setFill()
        r.fill()
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.minY, width: r.width, height: 1).fill()
    }

    var footerAttributes: [NSAttributedString.Key: Any] {
        [.font: font(11), .foregroundColor: palette.secondaryText]
    }

    /// Draws a key glyph (↩, esc…) and returns its width.
    func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10.5, bold: true), .foregroundColor: palette.secondaryText]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(18, ceil(size.width) + 9)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        palette.keycapFill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        (glyph as NSString).draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
        return w
    }

    func drawBorder(_ r: NSRect) {
        let border = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius - 0.5, yRadius: cornerRadius - 0.5)
        palette.border.setStroke()
        border.lineWidth = 1
        border.stroke()
    }

    // MARK: - Side preview window

    func drawPanelHeader(_ r: NSRect, title: String) {
        drawBody(r)
        palette.separator.setFill()
        NSRect(x: r.minX, y: r.maxY - 1, width: r.width, height: 1).fill()
        drawCentered(title, in: r, attributes: [.font: font(11.5, bold: true), .foregroundColor: palette.text])
    }

    func drawCentered(_ text: String, in r: NSRect, attributes: [NSAttributedString.Key: Any]) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingMiddle
        var a = attributes
        a[.paragraphStyle] = para
        let h = (text as NSString).size(withAttributes: a).height
        (text as NSString).draw(with: NSRect(x: r.minX + 12, y: r.midY - h / 2, width: r.width - 24, height: h + 1),
                                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: a)
    }

    // MARK: - Result list

    /// Drawn once at the top of the list (separator under the search area).
    func drawListEdge(width: CGFloat) {
        palette.separator.setFill()
        NSRect(x: 0, y: 0, width: width, height: 1).fill()
    }

    /// `full` spans the list width; `content` excludes the scroller.
    func drawRowBackground(full: NSRect, content: NSRect, index: Int, selected: Bool) {
        guard selected else { return }
        palette.accent.setFill()
        NSBezierPath(roundedRect: content.insetBy(dx: 8, dy: 2), xRadius: 8, yRadius: 8).fill()
    }

    func titleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: font(size), .foregroundColor: selected ? palette.selectedText : palette.text]
    }

    /// Added on top of `titleAttributes` for the letters that matched the query.
    func matchAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        selected ? [.font: font(size, bold: true)] : [.font: font(size, bold: true), .foregroundColor: palette.match]
    }

    func subtitleAttributes(size: CGFloat, selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: font(size), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
    }

    func shortcutAttributes(selected: Bool) -> [NSAttributedString.Key: Any] {
        [.font: font(11), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
    }

    /// The kind label ("App", "Archivo"…) right-aligned at `rightX`. Returns its width.
    func drawBadge(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(11), .foregroundColor: selected ? palette.selectedSecondaryText : palette.secondaryText]
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: NSPoint(x: rightX - size.width, y: midY - size.height / 2), withAttributes: attrs)
        return ceil(size.width)
    }

    /// Room the scroller takes at the right edge of the list.
    var scrollerReserve: CGFloat { 12 }

    /// `fraction`: visible part of the list; `position`: 0 at the top, 1 at the bottom.
    func drawScroller(in bounds: NSRect, fraction: CGFloat, position: CGFloat) {
        let track = NSRect(x: bounds.maxX - 8, y: 6, width: 4, height: bounds.height - 12)
        let th = max(20, track.height * fraction)
        let thumb = NSRect(x: track.minX, y: track.minY + (track.height - th) * position, width: track.width, height: th)
        palette.secondaryText.withAlphaComponent(0.45).setFill()
        NSBezierPath(roundedRect: thumb, xRadius: 2, yRadius: 2).fill()
    }

    // MARK: - Icons

    /// Icon of built-in commands and settings panes. Default: a flat rounded square.
    func drawCommandIcon(symbol: String, color: OrbColor, in r: NSRect) {
        let box = r.insetBy(dx: 3, dy: 3)
        let (dark, light) = color.colors
        let path = NSBezierPath(roundedRect: box, xRadius: box.width * 0.24, yRadius: box.width * 0.24)
        NSGradient(starting: NSColor(hex: light).blended(withFraction: 0.35, of: NSColor(hex: dark))!, ending: NSColor(hex: dark))!
            .draw(in: path, angle: 90)
        Self.drawSymbol(symbol, pointSize: box.height * 0.5, color: .white, at: NSPoint(x: box.midX, y: box.midY))
    }

    // MARK: - Helpers

    static func drawSymbol(_ name: String, pointSize: CGFloat, color: NSColor, weight: NSFont.Weight = .semibold, at center: NSPoint) {
        let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight).applying(.init(paletteColors: [color]))
        guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { return }
        let s = img.size
        img.draw(in: NSRect(x: center.x - s.width / 2, y: center.y - s.height / 2, width: s.width, height: s.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
