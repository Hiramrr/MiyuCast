import AppKit

/// Window chrome: title bar, search well, footer with key hints and status, and the outer
/// border, all drawn by the current theme.
final class LauncherRootView: NSView {
    var theme: ThemeRenderer { didSet { hintWidthCache.removeAll(keepingCapacity: true); needsDisplay = true } }
    var status = "" { didSet { if status != oldValue { setNeedsDisplay(footerRect) } } }
    private var hintWidthCache: [String: CGFloat] = [:]
    /// The window keeps a fixed size (so no graphics buffers are reallocated while typing);
    /// only this top part is painted, the rest stays transparent and click-through.
    /// Drawn here instead of by NSTextField: AppKit draws its placeholder higher than typed
    /// text while editing, which made the field look misaligned.
    var showsPlaceholder = true {
        didSet { if showsPlaceholder != oldValue { setNeedsDisplay(wellRect.insetBy(dx: -10, dy: -10)) } }
    }
    /// Overrides the theme's default search placeholder (e.g. in clipboard history mode).
    var placeholderOverride: String? {
        didSet { if placeholderOverride != oldValue { setNeedsDisplay(wellRect.insetBy(dx: -10, dy: -10)) } }
    }
    var placeholderX: CGFloat = 0

    var contentHeight: CGFloat = 200 { didSet { if contentHeight != oldValue { needsDisplay = true } } }

    static let defaultFooterHints: [(String, String)] = [("↩", "Abrir"), ("⌘↩", "Finder"), ("⌘C", "Copiar ruta"), ("esc", "Cerrar")]
    /// Context-sensitive hints shown on the left side of the footer.
    var footerHints: [(String, String)] = LauncherRootView.defaultFooterHints {
        didSet {
            let same = footerHints.count == oldValue.count
                && zip(footerHints, oldValue).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
            if !same { setNeedsDisplay(footerRect) }
        }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    init(frame: NSRect, theme: ThemeRenderer) {
        self.theme = theme
        super.init(frame: frame)
        wantsLayer = true
        canDrawSubviewsIntoLayer = true   // one backing surface for the whole UI
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }
    required init?(coder: NSCoder) { fatalError() }

    var contentRect: NSRect { NSRect(x: 0, y: 0, width: bounds.width, height: contentHeight) }
    var footerRect: NSRect { NSRect(x: 0, y: contentHeight - Metrics.footerH, width: bounds.width, height: Metrics.footerH) }
    var wellRect: NSRect { theme.wellRect(top: Metrics.titleH, width: bounds.width) }

    override func draw(_ dirtyRect: NSRect) {
        let b = contentRect
        guard dirtyRect.intersects(b) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: b, xRadius: Metrics.radius, yRadius: Metrics.radius).addClip()
        defer { NSGraphicsContext.restoreGraphicsState() }

        if Metrics.titleH > 0 {
            let titleRect = NSRect(x: 0, y: 0, width: b.width, height: Metrics.titleH)
            if dirtyRect.intersects(titleRect) { theme.drawTitleBar(titleRect) }
        }
        // Body behind the search well (and below the list when it is short)
        let bodyRect = NSRect(x: 0, y: Metrics.titleH, width: b.width, height: b.height - Metrics.titleH - Metrics.footerH)
        if dirtyRect.intersects(bodyRect) {
            theme.drawBody(bodyRect)
            if dirtyRect.intersects(wellRect.insetBy(dx: -12, dy: -12)) {
                theme.drawWell(wellRect)
                if showsPlaceholder { drawPlaceholder() }
            }
        }
        if dirtyRect.intersects(footerRect) { drawFooter() }
        theme.drawBorder(b)
    }

    private func drawPlaceholder() {
        let r = wellRect
        let f = theme.searchFont
        // Put the middle of the capitals on the middle of the well, like the typed text.
        let y = r.midY - f.ascender + f.capHeight / 2 + theme.placeholderNudge
        let text = placeholderOverride ?? theme.placeholder
        (text as NSString).draw(at: NSPoint(x: placeholderX, y: y),
                                withAttributes: [.font: f, .foregroundColor: theme.palette.placeholder])
    }

    /// Hints that don't fit before the status are left out (the wide fonts of some themes, or
    /// many hints at once), each on its own: a shorter one after it may still fit.
    private func drawFooter() {
        let fr = footerRect
        theme.drawFooter(fr)
        let midY = fr.midY
        let keycapY = (midY - 8).rounded()
        let label = theme.footerAttributes
        let ss = (status as NSString).size(withAttributes: label)
        let statusX = bounds.width - ss.width - 14
        var x: CGFloat = 12
        for (key, text) in footerHints {
            let w = keycapWidth(key) + 6 + labelWidth(text, label)
            guard x + w <= statusX - 16 else { continue }
            x += theme.drawKeycap(key, at: NSPoint(x: x, y: keycapY)) + 6
            ThemeRenderer.drawBaselineCentered(text, atX: x, midY: midY, attributes: label)
            x += labelWidth(text, label) + 14
        }
        ThemeRenderer.drawBaselineCentered(status, atX: statusX, midY: midY, attributes: label)
    }

    private func labelWidth(_ text: String, _ attributes: [NSAttributedString.Key: Any]) -> CGFloat {
        if let cached = hintWidthCache[text] { return cached }
        let w = (text as NSString).size(withAttributes: attributes).width
        hintWidthCache[text] = w
        return w
    }

    /// Each theme draws its own keycaps; their width is what drawing one off screen returns.
    private func keycapWidth(_ glyph: String) -> CGFloat {
        let key = "\u{1}keycap:" + glyph
        if let cached = hintWidthCache[key] { return cached }
        var w: CGFloat = 0
        if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
           let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            w = theme.drawKeycap(glyph, at: .zero)
            NSGraphicsContext.restoreGraphicsState()
        }
        hintWidthCache[key] = w
        return w
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        return p.y > contentHeight ? nil : super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if p.y < max(Metrics.titleH, wellRect.minY) { window?.performDrag(with: event) }
    }
}
