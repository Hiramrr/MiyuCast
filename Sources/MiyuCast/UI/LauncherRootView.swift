import AppKit

/// Window chrome: title bar, search well, footer with key hints and status, and the outer
/// border, all drawn by the current theme.
final class LauncherRootView: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var status = "" { didSet { setNeedsDisplay(footerRect) } }
    /// The window keeps a fixed size (so no graphics buffers are reallocated while typing);
    /// only this top part is painted, the rest stays transparent and click-through.
    /// Drawn here instead of by NSTextField: AppKit draws its placeholder higher than typed
    /// text while editing, which made the field look misaligned.
    var showsPlaceholder = true { didSet { if showsPlaceholder != oldValue { setNeedsDisplay(wellRect) } } }
    var placeholderX: CGFloat = 0

    var contentHeight: CGFloat = 200 { didSet { if contentHeight != oldValue { needsDisplay = true } } }

    static let footerHints = [("↩", "Abrir"), ("⌘↩", "Mostrar en Finder"), ("⌘⇧C", "Copiar ruta"), ("esc", "Cerrar")]
    /// On "most used", the selected result can be removed: ⌘⌫ takes the place of ⌘⇧C (same width budget).
    static let forgetHints = [("↩", "Abrir"), ("⌘↩", "Mostrar en Finder"), ("⌘⌫", "Quitar de aquí"), ("esc", "Cerrar")]
    var showsForgetHint = false { didSet { if showsForgetHint != oldValue { setNeedsDisplay(footerRect) } } }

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
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: b, xRadius: Metrics.radius, yRadius: Metrics.radius).addClip()
        defer { NSGraphicsContext.restoreGraphicsState() }

        if Metrics.titleH > 0 { theme.drawTitleBar(NSRect(x: 0, y: 0, width: b.width, height: Metrics.titleH)) }
        // Body behind the search well (and below the list when it is short)
        theme.drawBody(NSRect(x: 0, y: Metrics.titleH, width: b.width, height: b.height - Metrics.titleH - Metrics.footerH))
        theme.drawWell(wellRect)
        if showsPlaceholder { drawPlaceholder() }
        drawFooter()
        theme.drawBorder(b)
    }

    private func drawPlaceholder() {
        let r = wellRect
        let f = theme.searchFont
        // Put the middle of the capitals on the middle of the well, like the typed text.
        let y = r.midY - f.ascender + f.capHeight / 2 + theme.placeholderNudge
        (theme.placeholder as NSString).draw(at: NSPoint(x: placeholderX, y: y),
                                             withAttributes: [.font: f, .foregroundColor: theme.palette.placeholder])
    }

    private func drawFooter() {
        let fr = footerRect
        theme.drawFooter(fr)
        var x: CGFloat = 12
        let y = fr.minY + ((Metrics.footerH - 16) / 2).rounded(.down)
        let label = theme.footerAttributes
        for (key, text) in showsForgetHint ? Self.forgetHints : Self.footerHints {
            x += theme.drawKeycap(key, at: NSPoint(x: x, y: y)) + 5
            (text as NSString).draw(at: NSPoint(x: x, y: y + 1), withAttributes: label)
            x += (text as NSString).size(withAttributes: label).width + 14
        }
        let ss = (status as NSString).size(withAttributes: label)
        (status as NSString).draw(at: NSPoint(x: bounds.width - ss.width - 14, y: y + 1), withAttributes: label)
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
