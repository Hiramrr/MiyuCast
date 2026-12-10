import AppKit
import MiyuCore

/// Custom-drawn result list. Draws only the visible rows (with `ResultRowDrawer`); no table
/// view, no per-row views.
final class ResultsView: NSView {
    struct Row {
        let item: Item
        /// Computed lazily on first draw for visible rows only.
        var highlight: Set<Int>?
    }

    private(set) var rows: [Row] = []
    private var highlightProvider: ((Item) -> Set<Int>)?
    var selected = 0 {
        didSet {
            guard !suppressSelectionDidSet, selected != oldValue else { return }
            let oldTop = top
            ensureVisible()
            if top != oldTop {
                needsDisplay = true
                notifyIfHeightChanged(oldTop: oldTop)
            } else {
                invalidateRow(oldValue)
                invalidateRow(selected)
            }
            onSelectionChange?()
        }
    }
    var onSelectionChange: (() -> Void)?
    private(set) var top = 0
    var onOpen: ((Int) -> Void)?
    /// The user clicked or scrolled to a row (as opposed to the list being refilled).
    var onUserSelect: (() -> Void)?
    /// Standardized bundle paths of currently running apps (snapshotted when the launcher opens).
    var runningPaths: Set<String> = [] { didSet { if runningPaths != oldValue { needsDisplay = true } } }
    /// Row index → title of the section header drawn directly above that row. Empty in normal
    /// search, where the list lays out exactly as before (no header bands, no extra height).
    private(set) var sectionTitles: [Int: String] = [:]
    /// `item.id` → semantic status color (agent state…), drawn as a dot beside the badge.
    var statusColors: [String: NSColor] = [:] { didSet { if statusColors != oldValue { needsDisplay = true } } }
    /// Fires when scrolling changes how many headers are on screen (and so `preferredHeight`),
    /// so the owner can re-run `LauncherLayout.apply`.
    var onPreferredHeightChange: (() -> Void)?
    /// In the search list ⌘1 opens the app grid, so the first row shows no "⌘1".
    var skipsFirstShortcut = false { didSet { if skipsFirstShortcut != oldValue { needsDisplay = true } } }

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

    /// Replaces the displayed items and selection atomically, firing `onSelectionChange` once.
    /// `sections` maps a row index to the header drawn above it. Only the first
    /// `Metrics.maxSectionHeaders` are kept: the window reserves room for no more.
    func setRows(_ items: [Item], selected newSelected: Int = 0, sections: [Int: String] = [:],
                 highlight: ((Item) -> Set<Int>)? = nil) {
        highlightProvider = highlight
        rows = items.map { Row(item: $0, highlight: nil) }
        if sections.isEmpty {
            sectionTitles = [:]
        } else {
            let kept = sections.filter { $0.key >= 0 && $0.key < items.count }
                .sorted { $0.key < $1.key }.prefix(Metrics.maxSectionHeaders)
            sectionTitles = Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
        }
        top = 0
        scrollAccum = 0
        let clamped = items.isEmpty ? 0 : max(0, min(newSelected, items.count - 1))
        let changed = clamped != selected
        if changed {
            // Update without triggering didSet's partial invalidation (we repaint the whole list below).
            updateSelectedSilently(clamped)
        }
        ensureVisible()
        needsDisplay = true
        onSelectionChange?()
    }

    func clear() {
        highlightProvider = nil
        rows = []
        sectionTitles = [:]
        top = 0
        scrollAccum = 0
        updateSelectedSilently(0)
    }

    private var suppressSelectionDidSet = false
    private func updateSelectedSilently(_ value: Int) {
        suppressSelectionDidSet = true
        selected = value
        suppressSelectionDidSet = false
    }

    func move(_ d: Int) {
        let n = rows.count
        guard n > 0 else { return }
        selected = ((selected + d) % n + n) % n
    }

    private func ensureVisible() {
        if selected < top { top = selected }
        if selected >= top + Metrics.maxRows { top = selected - Metrics.maxRows + 1 }
    }

    // MARK: - Layout

    /// Number of headers above visible rows `0...v` (only rows `top + 0...v` can have one).
    private func headersThrough(visualIndex v: Int, top t: Int) -> Int {
        guard !sectionTitles.isEmpty, v >= 0 else { return 0 }
        return sectionTitles.keys.reduce(0) { $0 + ($1 >= t && $1 <= t + v ? 1 : 0) }
    }

    /// Top of visible row `v` (after the header above it, if any).
    private func rowOriginY(forVisualIndex v: Int) -> CGFloat {
        CGFloat(v) * Metrics.rowH + CGFloat(headersThrough(visualIndex: v, top: top)) * Metrics.sectionHeaderH
    }

    /// The row under `y`, or nil for a section header band or empty space.
    private func rowIndex(at y: CGFloat) -> Int? {
        guard y >= 0 else { return nil }
        let rowH = Metrics.rowH
        if sectionTitles.isEmpty {
            let idx = top + Int(y / rowH)
            return idx < rows.count ? idx : nil
        }
        for v in 0..<visibleCount {
            let y0 = rowOriginY(forVisualIndex: v)
            if y < y0 { return nil }   // in the header band above row v
            if y < y0 + rowH { return top + v }
        }
        return nil
    }

    /// Height the list needs for the rows on screen plus their section headers.
    var preferredHeight: CGFloat { height(top: top) }

    private func height(top t: Int) -> CGFloat {
        let n = visibleCount
        return CGFloat(n) * Metrics.rowH + CGFloat(headersThrough(visualIndex: n - 1, top: t)) * Metrics.sectionHeaderH
    }

    private func notifyIfHeightChanged(oldTop: Int) {
        guard !sectionTitles.isEmpty, height(top: oldTop) != height(top: top) else { return }
        onPreferredHeightChange?()
    }

    private func invalidateRow(_ index: Int) {
        let v = index - top
        guard v >= 0 && v < visibleCount else { return }
        // Expand vertically by 8pt so selection pill/gel drop shadows are fully cleared/redrawn.
        let r = NSRect(x: 0, y: rowOriginY(forVisualIndex: v), width: bounds.width, height: Metrics.rowH).insetBy(dx: 0, dy: -8)
        setNeedsDisplay(r.intersection(bounds))
    }

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        let contentW = scrollable ? w - theme.scrollerReserve : w
        let rowH = Metrics.rowH
        let drawer = ResultRowDrawer(theme: theme, compact: Appearance.settings.density == .compact)

        var y: CGFloat = 0
        for v in 0..<visibleCount {
            let idx = top + v
            if let title = sectionTitles[idx] {
                // Full width: opaque themes paint the band, and the scroller draws over it afterwards.
                let header = NSRect(x: 0, y: y, width: w, height: Metrics.sectionHeaderH)
                if dirtyRect.intersects(header) { theme.drawSectionHeader(title, in: header, isFirst: v == 0) }
                y += Metrics.sectionHeaderH
            }
            let full = NSRect(x: 0, y: y, width: w, height: rowH)
            y += rowH
            // Expand check vertically by 8pt to account for pill/gel drop shadows bleeding across row borders.
            guard dirtyRect.intersects(full.insetBy(dx: 0, dy: -8)) else { continue }
            let content = NSRect(x: 0, y: full.minY, width: contentW, height: rowH)
            let sel = idx == selected
            let item = rows[idx].item
            let running = item.kind == .app && item.path.map { runningPaths.contains($0) } == true
            theme.drawRowBackground(full: full, content: content, index: idx, selected: sel)
            drawer.draw(item, highlight: highlight(of: idx), selected: sel, isRunning: running,
                        statusColor: statusColors[item.id], visualIndex: v, skipsFirstShortcut: skipsFirstShortcut, in: content)
        }
        if dirtyRect.minY < 6 { theme.drawListEdge(width: w) }
        if scrollable && dirtyRect.maxX >= w - theme.scrollerReserve - 2 {
            let maxTop = rows.count - Metrics.maxRows
            theme.drawScroller(in: bounds, fraction: CGFloat(Metrics.maxRows) / CGFloat(rows.count),
                               position: maxTop > 0 ? CGFloat(top) / CGFloat(maxTop) : 0)
        }
    }

    /// Matched letters of row `idx`, computed the first time the row draws.
    private func highlight(of idx: Int) -> Set<Int> {
        if let cached = rows[idx].highlight { return cached }
        let computed = highlightProvider?(rows[idx].item) ?? []
        rows[idx].highlight = computed
        return computed
    }

    // MARK: - Mouse

    /// Builds the right-click menu for a row.
    var onContextMenu: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let p = convert(event.locationInWindow, from: nil)
        guard let idx = rowIndex(at: p.y) else { return nil }
        onUserSelect?()
        selected = idx
        return onContextMenu?(idx)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let idx = rowIndex(at: p.y) else { return }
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
        let oldTop = top
        top = max(0, min(rows.count - Metrics.maxRows, top - steps))
        notifyIfHeightChanged(oldTop: oldTop)
        onUserSelect?()
        selected = max(top, min(top + Metrics.maxRows - 1, selected))
        needsDisplay = true
    }
}
