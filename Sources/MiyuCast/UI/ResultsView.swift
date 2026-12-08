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
    /// The user clicked or scrolled to a row (as opposed to the list being refilled).
    var onUserSelect: (() -> Void)?

    var theme: ThemeRenderer { didSet { needsDisplay = true } }

    init(theme: ThemeRenderer) {
        self.theme = theme
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { theme.listIsOpaque }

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
        let contentW = scrollable ? w - theme.scrollerReserve : w
        let rowH = Metrics.rowH
        let compact = Appearance.settings.density == .compact
        for v in 0..<visibleCount {
            let idx = top + v
            let full = NSRect(x: 0, y: CGFloat(v) * rowH, width: w, height: rowH)
            let content = NSRect(x: 0, y: full.minY, width: contentW, height: rowH)
            let sel = idx == selected
            theme.drawRowBackground(full: full, content: content, index: idx, selected: sel)
            drawRow(rows[idx], selected: sel, visualIndex: v, in: content, compact: compact)
        }
        theme.drawListEdge(width: w)
        if scrollable {
            let maxTop = rows.count - Metrics.maxRows
            theme.drawScroller(in: bounds, fraction: CGFloat(Metrics.maxRows) / CGFloat(rows.count),
                               position: maxTop > 0 ? CGFloat(top) / CGFloat(maxTop) : 0)
        }
    }

    private static let truncating: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byTruncatingTail
        return p
    }()

    private func drawRow(_ row: Row, selected sel: Bool, visualIndex: Int, in r: NSRect, compact: Bool) {
        let iconSize: CGFloat = compact ? 22 : 32
        let iconRect = NSRect(x: r.minX + (compact ? 13 : 15), y: r.minY + ((r.height - iconSize) / 2).rounded(.down),
                              width: iconSize, height: iconSize)
        if let img = IconCache.shared.image(for: row.item.icon) {
            img.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        // right side: shortcut + kind badge
        var right = r.maxX - 16
        if visualIndex < 9 {
            let sc = "⌘\(visualIndex + 1)"
            let a = theme.shortcutAttributes(selected: sel)
            let s = (sc as NSString).size(withAttributes: a)
            (sc as NSString).draw(at: NSPoint(x: right - s.width, y: r.midY - s.height / 2), withAttributes: a)
            right -= s.width + 10
        }
        right -= theme.drawBadge(row.item.kind.label, rightX: right, midY: r.midY, selected: sel) + 10

        let textX = iconRect.maxX + (compact ? 10 : 12)
        let textW = right - textX
        let titleSize: CGFloat = compact ? 13 : 14
        var base = theme.titleAttributes(size: titleSize, selected: sel)
        base[.paragraphStyle] = Self.truncating
        let title = NSMutableAttributedString(string: row.item.title, attributes: base)
        if !row.highlight.isEmpty {
            let match = theme.matchAttributes(size: titleSize, selected: sel)
            var ci = 0
            var idx = row.item.title.startIndex
            while idx < row.item.title.endIndex {
                let next = row.item.title.index(after: idx)
                if row.highlight.contains(ci) { title.addAttributes(match, range: NSRange(idx..<next, in: row.item.title)) }
                ci += 1
                idx = next
            }
        }
        var subAttrs = theme.subtitleAttributes(size: compact ? 11 : 10.5, selected: sel)
        subAttrs[.paragraphStyle] = Self.truncating
        let sub = NSAttributedString(string: row.item.subtitle, attributes: subAttrs)
        let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]

        if compact {
            // One line: title, then the subtitle in the room left.
            let tw = min(ceil(title.size().width) + 1, textW)
            let th = title.size().height
            title.draw(with: NSRect(x: textX, y: r.midY - th / 2, width: tw, height: th + 1), options: opts)
            let sx = textX + tw + 10
            if right - sx > 40 {
                let sh = sub.size().height
                sub.draw(with: NSRect(x: sx, y: r.midY - sh / 2 + 1, width: right - sx, height: sh + 1), options: opts)
            }
        } else {
            title.draw(with: NSRect(x: textX, y: r.minY + 6, width: textW, height: 19), options: opts)
            sub.draw(with: NSRect(x: textX, y: r.minY + 25, width: textW, height: 15), options: opts)
        }
    }

    /// Builds the right-click menu for a row.
    var onContextMenu: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let p = convert(event.locationInWindow, from: nil)
        let idx = top + Int(p.y / Metrics.rowH)
        guard idx < rows.count else { return nil }
        onUserSelect?()
        selected = idx
        return onContextMenu?(idx)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let idx = top + Int(p.y / Metrics.rowH)
        guard idx < rows.count else { return }
        onUserSelect?()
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
        onUserSelect?()
        selected = max(top, min(top + Metrics.maxRows - 1, selected))
        needsDisplay = true
    }
}
