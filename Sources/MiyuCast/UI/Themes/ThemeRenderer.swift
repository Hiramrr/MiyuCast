import AppKit
import CoreText
import MiyuCore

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
    /// Inline code in agent replies.
    func codeFont(_ size: CGFloat) -> NSFont { .monospacedSystemFont(ofSize: size - 1, weight: .regular) }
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
        SymbolImage.draw("magnifyingglass", pointSize: 17, color: palette.secondaryText, at: NSPoint(x: r.minX + 20, y: r.midY))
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

    /// Draws `text` optically centered inside `rect` using its true CoreText glyph ink bounds,
    /// so symbols (`↩`, `⌘⌫`) and lowercase labels (`esc`, `comando`) sit dead-center.
    static func drawOptical(_ text: String, in rect: NSRect, attributes: [NSAttributedString.Key: Any]) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !ink.isEmpty else { return }
        ctx.saveGState()
        if let shadow = attributes[.shadow] as? NSShadow { shadow.set() }
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        let x = ((rect.midX - ink.midX) * 2).rounded() / 2
        let y = ((rect.midY + ink.midY) * 2).rounded() / 2
        ctx.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// Draws single-line `text` left-aligned at `x` with its capital height centered on `midY`.
    static func drawBaselineCentered(_ text: String, atX x: CGFloat, midY: CGFloat, attributes: [NSAttributedString.Key: Any]) {
        guard !text.isEmpty,
              let ctx = NSGraphicsContext.current?.cgContext,
              let font = attributes[.font] as? NSFont else { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        ctx.saveGState()
        if let shadow = attributes[.shadow] as? NSShadow { shadow.set() }
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        let baselineY = ((midY + font.capHeight / 2) * 2).rounded() / 2
        ctx.textPosition = CGPoint(x: x, y: baselineY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    /// Draws a key glyph (↩, esc…) and returns its width.
    func drawKeycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10.5, bold: true), .foregroundColor: palette.secondaryText]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(18, ceil(size.width) + 9)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        palette.keycapFill.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        Self.drawOptical(glyph, in: rect, attributes: attrs)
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

    private static let centeredTruncating: NSParagraphStyle = {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingMiddle
        return para
    }()

    func drawCentered(_ text: String, in r: NSRect, attributes: [NSAttributedString.Key: Any]) {
        var a = attributes
        a[.paragraphStyle] = Self.centeredTruncating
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

    /// Selection behind one cell of the app grid (`row`: its row, for striped themes).
    /// Default: the row selection, drawn in the cell.
    func drawGridSelection(in cell: NSRect, row: Int) {
        drawRowBackground(full: cell, content: cell, index: row, selected: true)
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

    /// Small Dock-style indicator dot drawn beside the badge of currently running apps.
    func drawRunningDot(rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let d: CGFloat = 5
        let rect = NSRect(x: rightX - d, y: (midY - d / 2).rounded(), width: d, height: d)
        let color = selected ? palette.selectedText.withAlphaComponent(0.9) : palette.accent
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
        return d
    }

    /// Semantic status dot (agent working, waiting, failed…) right-aligned at `rightX`, in place
    /// of the running dot. Returns its width.
    func drawStatusDot(color: NSColor, rightX: CGFloat, midY: CGFloat, selected: Bool) -> CGFloat {
        let rect = Self.statusDotRect(rightX: rightX, midY: midY)
        if selected {
            // A ring in the selection's text color keeps any hue legible on the highlight.
            palette.selectedText.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -1, dy: -1)).fill()
        }
        color.setFill()
        NSBezierPath(ovalIn: rect).fill()
        return rect.width
    }

    static let statusDotSize: CGFloat = 6

    /// Fills `path` with `color` and a soft halo of the same hue (LED / phosphor glow).
    static func fillGlowing(_ path: NSBezierPath, color: NSColor, blur: CGFloat, alpha: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow()
        s.shadowColor = color.withAlphaComponent(alpha)
        s.shadowOffset = .zero
        s.shadowBlurRadius = blur
        s.set()
        color.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    static func statusDotRect(rightX: CGFloat, midY: CGFloat) -> NSRect {
        let d = statusDotSize
        return NSRect(x: rightX - d, y: (midY - d / 2).rounded(), width: d, height: d)
    }

    // MARK: - Section headers

    /// Label above a group of rows ("AGENTES · T3 CODE"). `isFirst`: the header is the top of
    /// the list, where the list edge already separates it from the search area.
    func drawSectionHeader(_ title: String, in rect: NSRect, isFirst: Bool) {
        if !isFirst { drawSectionHairline(in: rect) }
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10, bold: true), .foregroundColor: palette.secondaryText, .kern: 0.6]
        Self.drawBaselineCentered(title.uppercased(), atX: rect.minX + 16, midY: rect.midY + 1, attributes: attrs)
    }

    /// 1pt rule along the top of a section header, inset like the list edge of inset themes.
    func drawSectionHairline(in rect: NSRect, color: NSColor? = nil) {
        (color ?? palette.separator).setFill()
        NSRect(x: rect.minX + 14, y: rect.minY + 1, width: rect.width - 28, height: 1).fill()
    }

    /// Draws `text` like `drawSectionHeader` does and returns where the text ends, for themes
    /// that run a rule from the label to the right edge.
    @discardableResult
    static func drawSectionLabel(_ text: String, in rect: NSRect, x: CGFloat, attributes: [NSAttributedString.Key: Any]) -> CGFloat {
        drawBaselineCentered(text, atX: x, midY: rect.midY + 1, attributes: attributes)
        return x + ceil((text as NSString).size(withAttributes: attributes).width)
    }

    /// A horizontal rule from `fromX` to `rect.maxX - 16` at the label's height; dashed if `dash` is set.
    static func drawSectionRule(in rect: NSRect, fromX: CGFloat, color: NSColor, dash: [CGFloat]? = nil) {
        let toX = rect.maxX - 16
        guard toX - fromX > 8 else { return }
        let y = (rect.midY + 1).rounded(.down) + 0.5   // pixel-aligned 1pt stroke
        let p = NSBezierPath()
        p.move(to: NSPoint(x: fromX, y: y))
        p.line(to: NSPoint(x: toX, y: y))
        p.lineWidth = 1
        if let dash { p.setLineDash(dash, count: dash.count, phase: 0) }
        color.setStroke()
        p.stroke()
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
        SymbolImage.draw(symbol, pointSize: box.height * 0.5, color: .white, at: NSPoint(x: box.midX, y: box.midY))
    }
}
