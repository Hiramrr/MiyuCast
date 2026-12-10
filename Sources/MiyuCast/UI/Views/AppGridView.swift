import AppKit
import MiyuCore

/// The "Apps" view: every installed app as a grid of big icons with the name underneath, like
/// Spotlight's app library. Custom-drawn like `ResultsView`: only the rows on screen are drawn,
/// and the theme paints the selection, so each look keeps its own pill, gel or highlight.
final class AppGridView: NSView {
    /// Apps: big icons with the name underneath. Gallery (`!imagen …`): fewer, bigger tiles
    /// with the picture filling them and the site underneath.
    enum Style {
        case apps, gallery

        var columns: Int { self == .apps ? 7 : 5 }
        var cellH: CGFloat { self == .apps ? 92 : 132 }
        var iconSize: CGFloat { self == .apps ? 52 : 100 }
    }

    /// Breathing room above the first and below the last row.
    static let padY: CGFloat = 6
    private static let padX: CGFloat = 6

    var style = Style.apps {
        didSet { if style != oldValue { topRow = 0; needsDisplay = true } }
    }
    private var columns: Int { style.columns }
    private var cellH: CGFloat { style.cellH }

    /// As many rows as fit where the result list goes, so the window never has to grow.
    var maxVisibleRows: Int { max(2, Int((Metrics.listAreaMaxH - 2 * Self.padY) / cellH)) }

    private(set) var items: [Item] = []
    private(set) var topRow = 0
    var selected = 0 {
        didSet {
            guard selected != oldValue else { return }
            ensureVisible()
            needsDisplay = true
            onSelectionChange?()
        }
    }
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    /// Standardized bundle paths of the apps that are open (a dot under their name).
    var runningPaths: Set<String> = [] { didSet { if runningPaths != oldValue { needsDisplay = true } } }
    var onOpen: ((Item) -> Void)?
    var onSelectionChange: (() -> Void)?
    var onContextMenu: ((Item) -> NSMenu?)?

    init(theme: ThemeRenderer) {
        self.theme = theme
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { theme.listIsOpaque }

    var rowCount: Int { (items.count + columns - 1) / columns }
    var visibleRows: Int { min(maxVisibleRows, rowCount) }
    private var scrollable: Bool { rowCount > maxVisibleRows }
    var preferredHeight: CGFloat { items.isEmpty ? 0 : CGFloat(visibleRows) * cellH + 2 * Self.padY }
    var selectedItem: Item? { selected >= 0 && selected < items.count ? items[selected] : nil }
    /// Index of the first app on screen (⌘2…⌘9 count from here; ⌘1 leaves the grid).
    var firstVisibleIndex: Int { topRow * columns }

    func setItems(_ newItems: [Item], selected newSelected: Int = 0) {
        items = newItems
        topRow = 0
        scrollAccum = 0
        let clamped = newItems.isEmpty ? 0 : max(0, min(newSelected, newItems.count - 1))
        if clamped != selected { selected = clamped } else { ensureVisible() }
        needsDisplay = true
        onSelectionChange?()
    }

    func clear() {
        items = []
        topRow = 0
        scrollAccum = 0
        selected = 0
    }

    // MARK: - Moving

    /// ← → step one app; ↑ ↓ one row, landing on the last app when the row below is shorter.
    func moveHorizontally(_ d: Int) {
        guard !items.isEmpty else { return }
        selected = max(0, min(items.count - 1, selected + d))
    }

    func moveVertically(_ rows: Int) {
        guard !items.isEmpty else { return }
        let target = selected + rows * columns
        if target < 0 {
            selected = selected % columns
        } else if target >= items.count {
            // Only move down if there is a row below at all.
            let lastRow = rowCount - 1
            if selected / columns < lastRow { selected = items.count - 1 }
        } else {
            selected = target
        }
    }

    private func ensureVisible() {
        let row = selected / columns
        if row < topRow { topRow = row }
        if row >= topRow + maxVisibleRows { topRow = row - maxVisibleRows + 1 }
    }

    // MARK: - Geometry

    private var contentWidth: CGFloat { bounds.width - (scrollable ? theme.scrollerReserve : 0) - 2 * Self.padX }
    private var cellW: CGFloat { (contentWidth / CGFloat(columns)).rounded(.down) }

    private func cellRect(visualRow v: Int, column c: Int) -> NSRect {
        let gridW = cellW * CGFloat(columns)
        let x0 = Self.padX + ((contentWidth - gridW) / 2).rounded(.down)
        return NSRect(x: x0 + CGFloat(c) * cellW, y: Self.padY + CGFloat(v) * cellH, width: cellW, height: cellH)
    }

    private func index(at p: NSPoint) -> Int? {
        for v in 0..<visibleRows {
            for c in 0..<columns where cellRect(visualRow: v, column: c).contains(p) {
                let i = (topRow + v) * columns + c
                return i < items.count ? i : nil
            }
        }
        return nil
    }

    // MARK: - Drawing

    private static let labelStyle: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        p.lineBreakMode = .byTruncatingTail
        // Geneva (Platinum) would rather squeeze letters together than truncate.
        p.allowsDefaultTighteningForTruncation = false
        p.tighteningFactorForTruncation = 0
        return p
    }()

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        let plain = theme.titleAttributes(size: 11.5, selected: false).merging([.paragraphStyle: Self.labelStyle]) { $1 }
        let picked = theme.titleAttributes(size: 11.5, selected: true).merging([.paragraphStyle: Self.labelStyle]) { $1 }

        // Opaque themes paint every row themselves (Aqua stripes, Platinum white).
        if theme.listIsOpaque {
            theme.drawRowBackground(full: NSRect(x: 0, y: 0, width: w, height: Self.padY), content: .zero, index: 0, selected: false)
            theme.drawRowBackground(full: NSRect(x: 0, y: bounds.maxY - Self.padY, width: w, height: Self.padY), content: .zero,
                                    index: max(0, visibleRows - 1), selected: false)
        }
        for v in 0..<visibleRows {
            let row = topRow + v
            let band = NSRect(x: 0, y: Self.padY + CGFloat(v) * cellH, width: w, height: cellH)
            guard dirtyRect.intersects(band.insetBy(dx: 0, dy: -8)) else { continue }
            if theme.listIsOpaque {
                theme.drawRowBackground(full: band, content: .zero, index: row, selected: false)
            }
            for c in 0..<columns {
                let i = row * columns + c
                guard i < items.count else { break }
                let cell = cellRect(visualRow: v, column: c)
                let sel = i == selected
                if sel { theme.drawGridSelection(in: cell, row: row) }
                drawCell(items[i], in: cell, selected: sel, attributes: sel ? picked : plain)
            }
        }
        if dirtyRect.minY < 6 { theme.drawListEdge(width: w) }
        if scrollable {
            let maxTop = rowCount - maxVisibleRows
            theme.drawScroller(in: bounds, fraction: CGFloat(maxVisibleRows) / CGFloat(rowCount),
                               position: maxTop > 0 ? CGFloat(topRow) / CGFloat(maxTop) : 0)
        }
    }

    private func drawCell(_ item: Item, in cell: NSRect, selected sel: Bool, attributes: [NSAttributedString.Key: Any]) {
        if style == .gallery { drawPicture(item, in: cell, selected: sel, attributes: attributes); return }
        let s = style.iconSize
        let midX = cell.midX.rounded()
        let iconRect = NSRect(x: midX - s / 2, y: cell.minY + 7, width: s, height: s)
        if let img = IconCache.shared.image(for: item.icon, size: s, selected: sel) {
            img.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        let label = NSRect(x: cell.minX + 8, y: iconRect.maxY + 4, width: cell.width - 16, height: 16)
        (item.title as NSString).draw(with: label, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                      attributes: attributes)
        // The running dot sits centered under the name, inside the selection (which every theme
        // insets at least 4pt from the cell's bottom edge).
        if let path = item.path, runningPaths.contains(path) {
            let d: CGFloat = 5
            _ = theme.drawRunningDot(rightX: midX + d / 2, midY: label.maxY + 5, selected: sel)
        }
    }

    /// A gallery tile: the picture cropped to a square, the site underneath. Tiles without a
    /// picture (the "more in Google" one) show their icon smaller, in the middle of the square.
    private func drawPicture(_ item: Item, in cell: NSRect, selected sel: Bool, attributes: [NSAttributedString.Key: Any]) {
        let s = style.iconSize
        let tile = NSRect(x: cell.midX.rounded() - s / 2, y: cell.minY + 7, width: s, height: s)
        if case .imageFile = item.icon {
            if let img = IconCache.shared.image(for: item.icon, size: s, selected: sel) {
                img.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            } else {
                theme.palette.secondaryText.withAlphaComponent(0.12).setFill()
                NSBezierPath(roundedRect: tile.insetBy(dx: 2, dy: 2), xRadius: 3, yRadius: 3).fill()
            }
        } else {
            let icon = tile.insetBy(dx: s * 0.25, dy: s * 0.25)
            IconCache.shared.image(for: item.icon, size: icon.width, selected: sel)?
                .draw(in: icon, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        let label = NSRect(x: cell.minX + 8, y: tile.maxY + 4, width: cell.width - 16, height: 16)
        (item.subtitle as NSString).draw(with: label, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                         attributes: attributes)
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        guard let i = index(at: convert(event.locationInWindow, from: nil)) else { return }
        selected = i
        onOpen?(items[i])   // one click opens, like Launchpad and Spotlight's app library
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let i = index(at: convert(event.locationInWindow, from: nil)) else { return nil }
        selected = i
        return onContextMenu?(items[i])
    }

    private var scrollAccum: CGFloat = 0
    override func scrollWheel(with event: NSEvent) {
        guard scrollable else { return }
        scrollAccum += event.scrollingDeltaY / (event.hasPreciseScrollingDeltas ? cellH / 2 : 1)
        let steps = Int(scrollAccum)
        guard steps != 0 else { return }
        scrollAccum -= CGFloat(steps)
        topRow = max(0, min(rowCount - maxVisibleRows, topRow - steps))
        // Keep the selection on screen, in the same column.
        let row = selected / columns, col = selected % columns
        let clampedRow = max(topRow, min(topRow + maxVisibleRows - 1, row))
        if clampedRow != row { selected = min(items.count - 1, clampedRow * columns + col) }
        needsDisplay = true
    }
}
