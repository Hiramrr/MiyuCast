import AppKit

/// Window chrome: brushed title bar, pinstriped search area with a
/// pill-shaped Aqua search well, and a metal status bar at the bottom.
final class AquaRootView: NSView {
    var status = "" { didSet { setNeedsDisplay(footerRect) } }
    /// The window keeps a fixed size (so no graphics buffers are reallocated while typing);
    /// only this top part is painted, the rest stays transparent and click-through.
    /// Drawn here instead of by NSTextField: AppKit draws its placeholder 4.5 pt higher than
    /// typed text while editing, which made the field look misaligned.
    var showsPlaceholder = true { didSet { if showsPlaceholder != oldValue { setNeedsDisplay(wellRect) } } }
    var placeholderX: CGFloat = 0
    static let placeholderNudge: CGFloat = 3.5   // measured on rendered pixels
    static let placeholder = "Buscar apps, archivos, ajustes o calcular…"

    var contentHeight: CGFloat = 200 { didSet { if contentHeight != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        canDrawSubviewsIntoLayer = true   // one backing surface for the whole UI
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }
    required init?(coder: NSCoder) { fatalError() }

    var contentRect: NSRect { NSRect(x: 0, y: 0, width: bounds.width, height: contentHeight) }
    var footerRect: NSRect { NSRect(x: 0, y: contentHeight - Metrics.footerH, width: bounds.width, height: Metrics.footerH) }
    var wellRect: NSRect { NSRect(x: 16, y: Metrics.titleH + 11, width: bounds.width - 32, height: 40) }

    override func draw(_ dirtyRect: NSRect) {
        let b = contentRect
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: b, xRadius: Metrics.radius, yRadius: Metrics.radius).addClip()
        defer { NSGraphicsContext.restoreGraphicsState() }
        // Title bar
        let tb = NSRect(x: 0, y: 0, width: b.width, height: Metrics.titleH)
        Aqua.metal.draw(in: tb, angle: 90)
        NSColor(white: 1, alpha: 0.9).setFill(); NSRect(x: 0, y: 0, width: b.width, height: 1).fill()
        let title: [NSAttributedString.Key: Any] = [.font: Aqua.font(13), .foregroundColor: NSColor(hex: 0x2B2B2B), .shadow: Aqua.engraved()]
        let ts = ("MiyuCast" as NSString).size(withAttributes: title)
        ("MiyuCast" as NSString).draw(at: NSPoint(x: b.midX - ts.width / 2, y: (Metrics.titleH - ts.height) / 2), withAttributes: title)
        NSColor(hex: 0x8A8A8A).setFill(); NSRect(x: 0, y: Metrics.titleH - 1, width: b.width, height: 1).fill()

        // Pinstriped body behind the search well (and below the list when it is short)
        Aqua.pinstripes(NSRect(x: 0, y: Metrics.titleH, width: b.width, height: b.height - Metrics.titleH - Metrics.footerH))
        drawWell()

        // Footer
        let fr = footerRect
        Aqua.footerMetal.draw(in: fr, angle: 90)
        NSColor(hex: 0x8E8E8E).setFill(); NSRect(x: 0, y: fr.minY, width: b.width, height: 1).fill()
        NSColor(white: 1, alpha: 0.7).setFill(); NSRect(x: 0, y: fr.minY + 1, width: b.width, height: 1).fill()
        var x: CGFloat = 12
        let y = fr.minY + 7
        let label: [NSAttributedString.Key: Any] = [.font: Aqua.font(10.5), .foregroundColor: NSColor(hex: 0x3D3D3D), .shadow: Aqua.engraved()]
        for (key, text) in [("↩", "Abrir"), ("⌘↩", "Mostrar en Finder"), ("⌘⇧C", "Copiar ruta"), ("esc", "Cerrar")] {
            x += Aqua.keycap(key, at: NSPoint(x: x, y: y)) + 5
            (text as NSString).draw(at: NSPoint(x: x, y: y + 1), withAttributes: label)
            x += (text as NSString).size(withAttributes: label).width + 14
        }
        let ss = (status as NSString).size(withAttributes: label)
        (status as NSString).draw(at: NSPoint(x: b.width - ss.width - 14, y: y + 1), withAttributes: label)

        // Outer hairline
        let border = NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: Metrics.radius - 0.5, yRadius: Metrics.radius - 0.5)
        NSColor(white: 0.25, alpha: 0.55).setStroke()
        border.lineWidth = 1
        border.stroke()
    }

    private func drawWell() {
        let r = wellRect
        let rad = r.height / 2
        // engraved white lip under the well
        NSColor(white: 1, alpha: 0.85).setFill()
        NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: 1), xRadius: rad, yRadius: rad).fill()
        let outer = NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad)
        Aqua.gradient([(0x6E6E6E, 0), (0xA9A9A9, 1)]).draw(in: outer, angle: 90)
        let inner = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: rad - 1, yRadius: rad - 1)
        NSColor.white.setFill(); inner.fill()
        // inner top shadow
        NSGraphicsContext.saveGraphicsState()
        inner.addClip()
        NSGradient(starting: NSColor(white: 0, alpha: 0.22), ending: NSColor(white: 0, alpha: 0))!
            .draw(in: NSRect(x: r.minX, y: r.minY + 1, width: r.width, height: 5), angle: 90)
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

        if showsPlaceholder {
            let f = Aqua.font(19)
            // Put the middle of the capitals on the middle of the well, like the typed text.
            let y = r.midY - f.ascender + f.capHeight / 2 + Self.placeholderNudge
            (Self.placeholder as NSString).draw(at: NSPoint(x: placeholderX, y: y),
                                                withAttributes: [.font: f, .foregroundColor: NSColor(hex: 0xA2A2A2)])
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        return p.y > contentHeight ? nil : super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if p.y < Metrics.titleH { window?.performDrag(with: event) }
    }
}
