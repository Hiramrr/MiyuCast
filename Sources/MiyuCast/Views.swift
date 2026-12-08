import AppKit

enum Metrics {
    static let width: CGFloat = 680
    static let titleH: CGFloat = 26
    static let searchH: CGFloat = 62
    static let rowH: CGFloat = 46
    static let footerH: CGFloat = 30
    static let maxRows = 8
    static let radius: CGFloat = 11
    static let maxHeight = titleH + searchH + CGFloat(maxRows) * rowH + footerH
}

final class LauncherPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.maxHeight),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let h = keyHandler, h(event) { return }
        super.sendEvent(event)
    }
}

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

/// Centers the text line inside the field, for both the placeholder (drawn by the cell)
/// and typed text (drawn by the field editor, which uses the same drawing rect).
final class CenteredTextFieldCell: NSTextFieldCell {
    // Lucida Grande's tall line box sits glyphs high, and the field editor adds its own
    // 4.5 pt offset; both values were measured on rendered pixels so the caps sit dead center.
    var drawNudge: CGFloat = 8
    var editNudge: CGFloat = 3.5

    private func centered(_ rect: NSRect, _ nudge: CGFloat) -> NSRect {
        let f = font ?? Aqua.font(19)
        let lineH = ceil(f.ascender - f.descender + f.leading)
        var r = rect
        r.origin.y += ((rect.height - lineH) / 2 + nudge).rounded(.down)
        r.size.height = lineH
        return r
    }


    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        super.drawInterior(withFrame: centered(cellFrame, drawNudge), in: controlView)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: centered(rect, editNudge), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: centered(rect, editNudge), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}

final class AquaSearchField: NSTextField {
    override class var cellClass: AnyClass? {
        get { CenteredTextFieldCell.self }
        set {}
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        isBezeled = false
        drawsBackground = false
        focusRingType = .none
        font = Aqua.font(19)
        textColor = NSColor(hex: 0x161616)
        usesSingleLineMode = true
        cell?.wraps = false
        cell?.isScrollable = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        (currentEditor() as? NSTextView)?.insertionPointColor = Aqua.highlightBlue
        return ok
    }
}

/// Custom-drawn result list. Draws only the visible rows; no table view, no per-row views.
final class ResultsView: NSView {
    struct Row {
        let item: Item
        let highlight: Set<Int>
    }

    var rows: [Row] = [] { didSet { top = 0; selected = 0; needsDisplay = true } }
    var selected = 0 { didSet { ensureVisible(); needsDisplay = true; onSelectionChange?() } }
    var onSelectionChange: (() -> Void)?
    private(set) var top = 0
    var onOpen: ((Int) -> Void)?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    var visibleCount: Int { min(Metrics.maxRows, rows.count) }
    private var scrollable: Bool { rows.count > Metrics.maxRows }

    func move(_ d: Int) {
        guard !rows.isEmpty else { return }
        selected = (selected + d + rows.count) % rows.count
    }

    private func ensureVisible() {
        if selected < top { top = selected }
        if selected >= top + Metrics.maxRows { top = selected - Metrics.maxRows + 1 }
    }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        let contentW = scrollable ? w - 16 : w
        for v in 0..<visibleCount {
            let idx = top + v
            let r = NSRect(x: 0, y: CGFloat(v) * Metrics.rowH, width: w, height: Metrics.rowH)
            (idx % 2 == 0 ? NSColor.white : Aqua.rowStripe).setFill()
            r.fill()
            drawRow(rows[idx], index: idx, visualIndex: v, in: NSRect(x: 0, y: r.minY, width: contentW, height: r.height))
        }
        // top edge: dark line + soft inner shadow, like an Aqua scroll view
        NSColor(hex: 0x9A9A9A).setFill(); NSRect(x: 0, y: 0, width: w, height: 1).fill()
        NSGradient(starting: NSColor(white: 0, alpha: 0.12), ending: NSColor(white: 0, alpha: 0))!
            .draw(in: NSRect(x: 0, y: 1, width: w, height: 4), angle: 90)
        if scrollable { drawScroller(x: w - 15) }
    }

    private static let selShadow: NSShadow = {
        let s = NSShadow()
        s.shadowColor = NSColor(hex: 0x0A2559, alpha: 0.75)
        s.shadowOffset = NSSize(width: 0, height: -1)
        s.shadowBlurRadius = 1.5
        return s
    }()

    private func drawRow(_ row: Row, index: Int, visualIndex: Int, in r: NSRect) {
        let sel = index == selected
        if sel { Aqua.gel(r.insetBy(dx: 6, dy: 3), radius: 9) }

        let iconRect = NSRect(x: r.minX + 15, y: r.minY + 7, width: 32, height: 32)
        if let img = IconCache.shared.image(for: row.item.icon) {
            img.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        // right side: shortcut + kind badge
        var right = r.maxX - 16
        if visualIndex < 9 {
            let sc = "⌘\(visualIndex + 1)"
            let a: [NSAttributedString.Key: Any] = [.font: Aqua.font(10.5), .foregroundColor: sel ? NSColor(white: 1, alpha: 0.85) : NSColor(hex: 0x9A9A9A)]
            let s = (sc as NSString).size(withAttributes: a)
            (sc as NSString).draw(at: NSPoint(x: right - s.width, y: r.midY - s.height / 2), withAttributes: a)
            right -= s.width + 10
        }
        right -= Aqua.capsule(row.item.kind.label, rightX: right, midY: r.midY, selected: sel) + 10

        let textX = iconRect.maxX + 12
        let textW = right - textX
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        let base: [NSAttributedString.Key: Any] = [
            .font: Aqua.font(14), .foregroundColor: sel ? NSColor.white : NSColor(hex: 0x1C1C1C), .paragraphStyle: para,
        ] .merging(sel ? [.shadow: Self.selShadow] : [:]) { a, _ in a }
        let title = NSMutableAttributedString(string: row.item.title, attributes: base)
        if !row.highlight.isEmpty {
            var ci = 0
            var idx = row.item.title.startIndex
            while idx < row.item.title.endIndex {
                let next = row.item.title.index(after: idx)
                if row.highlight.contains(ci) {
                    let nr = NSRange(idx..<next, in: row.item.title)
                    title.addAttribute(.font, value: Aqua.font(14, bold: true), range: nr)
                    if !sel { title.addAttribute(.foregroundColor, value: Aqua.highlightBlue, range: nr) }
                }
                ci += 1
                idx = next
            }
        }
        title.draw(with: NSRect(x: textX, y: r.minY + 6, width: textW, height: 19), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let sub = NSAttributedString(string: row.item.subtitle, attributes: [
            .font: Aqua.font(10.5), .foregroundColor: sel ? NSColor(white: 1, alpha: 0.9) : NSColor(hex: 0x808080), .paragraphStyle: para,
        ].merging(sel ? [.shadow: Self.selShadow] : [:]) { a, _ in a })
        sub.draw(with: NSRect(x: textX, y: r.minY + 25, width: textW, height: 15), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    /// Classic Aqua scroller: pinstriped track with a blue gel thumb.
    private func drawScroller(x: CGFloat) {
        let h = bounds.height
        let track = NSRect(x: x, y: 4, width: 11, height: h - 8)
        let tp = NSBezierPath(roundedRect: track, xRadius: 5.5, yRadius: 5.5)
        Aqua.gradient([(0xC9C9C9, 0), (0xF4F4F4, 0.4), (0xFFFFFF, 1)]).draw(in: tp, angle: 0)
        NSColor(hex: 0xA8A8A8).setStroke(); tp.lineWidth = 0.8; tp.stroke()
        let frac = CGFloat(Metrics.maxRows) / CGFloat(rows.count)
        let th = max(24, track.height * frac)
        let maxTop = rows.count - Metrics.maxRows
        let ty = track.minY + (track.height - th) * (maxTop > 0 ? CGFloat(top) / CGFloat(maxTop) : 0)
        let thumb = NSRect(x: x + 0.5, y: ty, width: 10, height: th)
        let p = NSBezierPath(roundedRect: thumb, xRadius: 5, yRadius: 5)
        Aqua.blueGelSide.draw(in: p, angle: 0)
        Aqua.gloss.draw(in: NSBezierPath(roundedRect: NSRect(x: thumb.minX + 2, y: thumb.minY + 3, width: 3.5, height: thumb.height - 6), xRadius: 1.75, yRadius: 1.75), angle: 0)
        NSColor(hex: 0x2457AE).setStroke(); p.lineWidth = 0.8; p.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let idx = top + Int(p.y / Metrics.rowH)
        guard idx < rows.count else { return }
        selected = idx
        if event.clickCount >= 2 { onOpen?(idx) }
    }

    private var scrollAccum: CGFloat = 0
    override func scrollWheel(with event: NSEvent) {
        guard scrollable else { return }
        scrollAccum += event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? Metrics.rowH : 1)
        let steps = Int(scrollAccum)
        guard steps != 0 else { return }
        scrollAccum -= CGFloat(steps)
        top = max(0, min(rows.count - Metrics.maxRows, top - steps))
        selected = max(top, min(top + Metrics.maxRows - 1, selected))
        needsDisplay = true
    }
}
