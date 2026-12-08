import AppKit
import MiyuCore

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
