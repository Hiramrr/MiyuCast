import AppKit

/// Interactive themed push button (supports text or SF Symbol, rectangular or circular).
final class ThemedButton: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var title: String? { didSet { needsDisplay = true } }
    var symbol: String? { didSet { needsDisplay = true } }
    var isEnabled = true { didSet { needsDisplay = true } }
    var isPrimary = false { didSet { needsDisplay = true } }
    var isCircular = false { didSet { needsDisplay = true } }
    var onClick: (() -> Void)?

    private var isPressed = false
    private var isHovered = false
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, title: String? = nil, symbol: String? = nil,
         primary: Bool = false, circular: Bool = false, onClick: (() -> Void)? = nil) {
        self.theme = theme
        self.title = title
        self.symbol = symbol
        self.isPrimary = primary
        self.isCircular = circular
        self.onClick = onClick
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func draw(_ dirtyRect: NSRect) {
        SettingsChrome.drawButton(
            bounds,
            title: title,
            symbol: symbol,
            pressed: isPressed,
            hovered: isHovered,
            enabled: isEnabled,
            primary: isPrimary,
            radius: isCircular ? bounds.height / 2 : nil,
            theme: theme
        )
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let wasPressed = isPressed
        isPressed = false
        needsDisplay = true
        guard isEnabled, wasPressed else { return }
        let p = convert(event.locationInWindow, from: nil)
        if bounds.contains(p) { onClick?() }
    }
}

/// Compact multi-segment control (used for `◀ | ▶` history navigation, `[+][-]` list buttons, and compact option strips).
final class ThemedSegmentedBar: NSView {
    struct Segment {
        var title: String?
        var symbol: String?
        var isEnabled: Bool = true
        var isSelected: Bool = false
    }

    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var segments: [Segment] { didSet { needsDisplay = true } }
    var isEnabled = true { didSet { needsDisplay = true } }
    var onSelect: ((Int) -> Void)?

    private var pressedIndex: Int?
    private var hoveredIndex: Int?
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, segments: [Segment], onSelect: ((Int) -> Void)? = nil) {
        self.theme = theme
        self.segments = segments
        self.onSelect = onSelect
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    private func segmentIndex(at p: NSPoint) -> Int? {
        guard !segments.isEmpty, bounds.contains(p) else { return nil }
        let w = bounds.width / CGFloat(segments.count)
        return min(segments.count - 1, max(0, Int(p.x / w)))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !segments.isEmpty else { return }
        let rad = SettingsChrome.controlCornerRadius(for: theme)
        let segW = bounds.width / CGFloat(segments.count)

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: bounds, xRadius: rad, yRadius: rad).addClip()
        for (i, seg) in segments.enumerated() {
            let r = NSRect(x: CGFloat(i) * segW, y: 0, width: segW, height: bounds.height)
            let enabled = isEnabled && seg.isEnabled
            let pressed = pressedIndex == i
            let hovered = hoveredIndex == i
            SettingsChrome.drawButton(
                r.insetBy(dx: -0.5, dy: 0),
                title: seg.title,
                symbol: seg.symbol,
                pressed: pressed,
                hovered: hovered,
                enabled: enabled,
                primary: seg.isSelected,
                radius: 0,
                theme: theme
            )
            if i > 0 {
                SettingsChrome.controlBorder(for: theme).setFill()
                NSRect(x: r.minX.rounded(), y: 1, width: 1, height: bounds.height - 2).fill()
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        // Outer frame
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: max(0, rad - 0.5), yRadius: max(0, rad - 0.5))
        SettingsChrome.controlBorder(for: theme).withAlphaComponent(isEnabled ? 1 : 0.45).setStroke()
        border.lineWidth = 1
        border.stroke()
    }

    override func mouseMoved(with event: NSEvent) {
        let idx = segmentIndex(at: convert(event.locationInWindow, from: nil))
        if idx != hoveredIndex { hoveredIndex = idx; needsDisplay = true }
    }

    override func mouseExited(with event: NSEvent) {
        hoveredIndex = nil
        pressedIndex = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let idx = segmentIndex(at: convert(event.locationInWindow, from: nil)), segments[idx].isEnabled else { return }
        pressedIndex = idx
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let prev = pressedIndex
        pressedIndex = nil
        needsDisplay = true
        guard isEnabled, let prev, let idx = segmentIndex(at: convert(event.locationInWindow, from: nil)),
              idx == prev, segments[idx].isEnabled else { return }
        onSelect?(idx)
    }
}

/// High-density themed checkbox with crisp label.
final class ThemedCheckbox: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var title: String { didSet { needsDisplay = true } }
    var isChecked: Bool { didSet { needsDisplay = true } }
    var isEnabled = true { didSet { needsDisplay = true } }
    var onToggle: ((Bool) -> Void)?

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, title: String, checked: Bool, onToggle: ((Bool) -> Void)? = nil) {
        self.theme = theme
        self.title = title
        self.isChecked = checked
        self.onToggle = onToggle
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 0, y: ((bounds.height - 14) / 2).rounded(), width: 14, height: 14)
        SettingsChrome.drawCheckbox(box, checked: isChecked, enabled: isEnabled, theme: theme)

        let fg = isEnabled ? theme.palette.text : theme.palette.secondaryText.withAlphaComponent(0.6)
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: theme.font(11.8), .foregroundColor: fg, .paragraphStyle: para]
        let h = (title as NSString).size(withAttributes: attrs).height
        let textRect = NSRect(x: 20, y: ((bounds.height - h) / 2).rounded(), width: max(10, bounds.width - 20), height: h + 2)
        (title as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isChecked.toggle()
        onToggle?(isChecked)
    }
}

/// High-density themed radio option row.
final class ThemedRadioOption: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var title: String { didSet { needsDisplay = true } }
    var isSelected: Bool { didSet { needsDisplay = true } }
    var isEnabled = true { didSet { needsDisplay = true } }
    var onSelect: (() -> Void)?

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, title: String, selected: Bool, onSelect: (() -> Void)? = nil) {
        self.theme = theme
        self.title = title
        self.isSelected = selected
        self.onSelect = onSelect
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSRect(x: 0, y: ((bounds.height - 14) / 2).rounded(), width: 14, height: 14)
        SettingsChrome.drawRadio(circle, selected: isSelected, enabled: isEnabled, theme: theme)

        let fg = isEnabled ? theme.palette.text : theme.palette.secondaryText.withAlphaComponent(0.6)
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [.font: theme.font(11.8), .foregroundColor: fg, .paragraphStyle: para]
        let h = (title as NSString).size(withAttributes: attrs).height
        let textRect = NSRect(x: 20, y: ((bounds.height - h) / 2).rounded(), width: max(10, bounds.width - 20), height: h + 2)
        (title as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        onSelect?()
    }
}

/// Crisp themed static text label (single-line or wrapped multi-line).
final class ThemedLabel: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var text: String { didSet { needsDisplay = true } }
    var fontSize: CGFloat
    var bold: Bool
    var secondary: Bool
    var alignment: NSTextAlignment
    var wraps: Bool
    var monospace: Bool

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, text: String, fontSize: CGFloat = 12,
         bold: Bool = false, secondary: Bool = false, alignment: NSTextAlignment = .left,
         wraps: Bool = false, monospace: Bool = false) {
        self.theme = theme
        self.text = text
        self.fontSize = fontSize
        self.bold = bold
        self.secondary = secondary
        self.alignment = alignment
        self.wraps = wraps
        self.monospace = monospace
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let font: NSFont = monospace
            ? .monospacedSystemFont(ofSize: fontSize, weight: bold ? .semibold : .regular)
            : theme.font(fontSize, bold: bold)
        let fg = secondary ? theme.palette.secondaryText : theme.palette.text
        let para = NSMutableParagraphStyle()
        para.alignment = alignment
        para.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
        if wraps { para.lineSpacing = 1.5 }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fg,
            .paragraphStyle: para,
        ]
        if wraps {
            (text as NSString).draw(with: bounds, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
        } else {
            let h = (text as NSString).size(withAttributes: attrs).height
            let r = NSRect(x: 0, y: ((bounds.height - h) / 2).rounded(), width: bounds.width, height: h + 2)
            (text as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
        }
    }
}

/// Horizontal etched divider matching Mac OS X Preferences styling.
final class ThemedDivider: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer) {
        self.theme = theme
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        SettingsChrome.drawEtchedDivider(y: 0, x: 0, width: bounds.width, theme: theme)
    }
}

/// Top-right inspector header: status LED + bold title + concise 2-line description + action button.
final class ThemedStatusHeader: NSView {
    var theme: ThemeRenderer {
        didSet {
            actionButton.theme = theme
            needsDisplay = true
        }
    }
    var statusTitle: String { didSet { needsDisplay = true } }
    var detailText: String { didSet { needsDisplay = true } }
    var isActive: Bool { didSet { needsDisplay = true } }
    var actionTitle: String? {
        didSet {
            actionButton.title = actionTitle
            actionButton.isHidden = actionTitle == nil
            layoutButton()
        }
    }
    var actionEnabled = true { didSet { actionButton.isEnabled = actionEnabled } }
    var onAction: (() -> Void)? {
        didSet { actionButton.onClick = onAction }
    }

    private let actionButton: ThemedButton

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, statusTitle: String, detailText: String,
         isActive: Bool, actionTitle: String? = nil, onAction: (() -> Void)? = nil) {
        self.theme = theme
        self.statusTitle = statusTitle
        self.detailText = detailText
        self.isActive = isActive
        self.actionTitle = actionTitle
        self.onAction = onAction
        self.actionButton = ThemedButton(frame: .zero, theme: theme, title: actionTitle, onClick: onAction)
        super.init(frame: frame)
        actionButton.isHidden = actionTitle == nil
        addSubview(actionButton)
        layoutButton()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        layoutButton()
    }

    private func layoutButton() {
        guard let t = actionTitle else { return }
        let tw = (t as NSString).size(withAttributes: [.font: theme.font(11.5)]).width
        let w = max(92, ceil(tw) + 26)
        actionButton.frame = NSRect(x: bounds.width - w, y: bounds.height - 26, width: w, height: 22)
    }

    override func draw(_ dirtyRect: NSRect) {
        // LED dot
        let led = NSRect(x: 0, y: 4, width: 11, height: 11)
        SettingsChrome.drawStatusLED(led, active: isActive, theme: theme)

        // Status title (single-line truncated cleanly so long theme names never overflow)
        let titlePara = NSMutableParagraphStyle()
        titlePara.lineBreakMode = .byTruncatingTail
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(12.5, bold: true),
            .foregroundColor: theme.palette.text,
            .paragraphStyle: titlePara,
        ]
        let th = (statusTitle as NSString).size(withAttributes: titleAttrs).height
        (statusTitle as NSString).draw(
            with: NSRect(x: 18, y: (9.5 - th / 2).rounded(), width: max(20, bounds.width - 18), height: th + 2),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: titleAttrs
        )

        // 2-line description
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byWordWrapping
        para.lineSpacing = 1.0
        let descAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(11.2),
            .foregroundColor: theme.palette.text.withAlphaComponent(0.84),
            .paragraphStyle: para,
        ]
        let descRect = NSRect(x: 0, y: 20, width: bounds.width, height: 35)
        (detailText as NSString).draw(with: descRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: descAttrs)
    }
}

/// High-density scrollable bordered list/table matching both the left "On | Service" pane
/// and the right inset lists (themes, excluded folders, web bangs, remembered items, app folders).
final class ThemedInsetListView: NSView {
    struct Row {
        var id: String
        var title: String
        var subtitle: String?
        var trailing: String?
        var checked: Bool?          // nil = no checkbox; Bool = interactive checkbox in left column
        var symbol: String?         // drawn in left column when checked == nil
        var swatchHexes: (bg: UInt32, accent: UInt32)?
        var isHeader: Bool = false  // section divider header row (non-selectable)
        var dimmed: Bool = false
    }

    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var headerLeft: String?
    var headerRight: String?
    var leftColumnWidth: CGFloat = 34
    var rowHeight: CGFloat = 23
    var usesStripes = false
    var isEnabled = true { didSet { needsDisplay = true } }
    var rows: [Row] = [] {
        didSet {
            clampScroll()
            needsDisplay = true
        }
    }
    var selectedID: String? { didSet { needsDisplay = true } }

    var onSelect: ((String) -> Void)?
    var onToggleCheck: ((String, Bool) -> Void)?
    var onDoubleClick: ((String) -> Void)?
    var onScroll: ((CGFloat) -> Void)?

    private var scrollOffset: CGFloat = 0

    /// Current vertical scroll (clamped). Set after `rows` so clamping uses the right content height.
    var scrollPosition: CGFloat {
        get { scrollOffset }
        set { scrollOffset = newValue; clampScroll(); needsDisplay = true }
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, headerLeft: String? = nil, headerRight: String? = nil) {
        self.theme = theme
        self.headerLeft = headerLeft
        self.headerRight = headerRight
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    private var hasHeader: Bool { headerLeft != nil || headerRight != nil }
    private var headerHeight: CGFloat { hasHeader ? 20 : 0 }
    private var bodyRect: NSRect {
        NSRect(x: 1, y: 1 + headerHeight, width: max(0, bounds.width - 2), height: max(0, bounds.height - 2 - headerHeight))
    }
    private var contentHeight: CGFloat { CGFloat(rows.count) * rowHeight }
    private var maxScroll: CGFloat { max(0, contentHeight - bodyRect.height) }

    private func clampScroll() {
        scrollOffset = min(max(0, scrollOffset), maxScroll)
    }

    func scrollToSelected() {
        guard let selectedID, let idx = rows.firstIndex(where: { $0.id == selectedID }) else { return }
        let rowTop = CGFloat(idx) * rowHeight
        let rowBottom = rowTop + rowHeight
        if rowTop < scrollOffset {
            scrollOffset = rowTop
        } else if rowBottom > scrollOffset + bodyRect.height {
            scrollOffset = rowBottom - bodyRect.height
        }
        clampScroll()
        needsDisplay = true
        onScroll?(scrollOffset)
    }

    /// Puts the selected row in the middle of the visible area (first display only).
    func centerOnSelected() {
        guard let selectedID, let idx = rows.firstIndex(where: { $0.id == selectedID }) else { return }
        let rowTop = CGFloat(idx) * rowHeight
        scrollOffset = rowTop - (bodyRect.height - rowHeight) / 2
        clampScroll()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        SettingsChrome.drawInsetBox(bounds, theme: theme)

        let inner = bounds.insetBy(dx: 1, dy: 1)
        guard inner.width > 2, inner.height > 2 else { return }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: inner).addClip()

        // Column Header
        if hasHeader {
            let hr = NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: headerHeight)
            SettingsChrome.drawTableHeader(hr, theme: theme)
            let hAttrs: [NSAttributedString.Key: Any] = [
                .font: theme.font(10.5, bold: true),
                .foregroundColor: theme.palette.secondaryText,
            ]
            if let left = headerLeft {
                let lr = NSRect(x: hr.minX, y: hr.minY, width: leftColumnWidth, height: hr.height)
                ThemeRenderer.drawOptical(left, in: lr, attributes: hAttrs)
                SettingsChrome.controlBorder(for: theme).withAlphaComponent(0.55).setFill()
                NSRect(x: hr.minX + leftColumnWidth, y: hr.minY + 2, width: 1, height: hr.height - 4).fill()
            }
            if let right = headerRight {
                let startX = headerLeft != nil ? hr.minX + leftColumnWidth + 7 : hr.minX + 8
                ThemeRenderer.drawBaselineCentered(right, atX: startX, midY: hr.midY, attributes: hAttrs)
            }
        }

        // Rows
        let br = bodyRect
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: br).addClip()

        let showScroller = maxScroll > 0.5
        let scrollerW: CGFloat = showScroller ? 10 : 0
        let firstIdx = max(0, Int(floor(scrollOffset / rowHeight)))
        let lastIdx = min(rows.count - 1, Int(ceil((scrollOffset + br.height) / rowHeight)))

        if firstIdx <= lastIdx {
            for i in firstIdx...lastIdx {
                let row = rows[i]
                let y = br.minY + CGFloat(i) * rowHeight - scrollOffset
                let rowRect = NSRect(x: br.minX, y: y, width: br.width, height: rowHeight)
                let selected = !row.isHeader && row.id == selectedID

                if row.isHeader {
                    SettingsChrome.headerSurface(for: theme).withAlphaComponent(0.75).setFill()
                    rowRect.fill()
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: theme.font(10, bold: true),
                        .foregroundColor: theme.palette.secondaryText,
                    ]
                    ThemeRenderer.drawBaselineCentered(row.title.uppercased(), atX: rowRect.minX + 8, midY: rowRect.midY, attributes: attrs)
                    continue
                }

                if selected {
                    SettingsChrome.drawTableRowSelection(rowRect, theme: theme)
                } else if usesStripes && i % 2 == 1 {
                    SettingsChrome.rowStripe(for: theme).setFill()
                    rowRect.fill()
                }

                let textAlpha: CGFloat = row.dimmed ? 0.45 : 1.0
                var textX = rowRect.minX + 8

                // Left column: checkbox, swatch, or symbol
                if let checked = row.checked {
                    let cb = NSRect(x: rowRect.minX + ((leftColumnWidth - 13) / 2).rounded(),
                                    y: rowRect.minY + ((rowHeight - 13) / 2).rounded(),
                                    width: 13, height: 13)
                    SettingsChrome.drawCheckbox(cb, checked: checked, enabled: isEnabled, onSelectedRow: selected, theme: theme)
                    textX = rowRect.minX + leftColumnWidth + 7
                } else if let swatch = row.swatchHexes {
                    let sw = NSRect(x: rowRect.minX + 8, y: rowRect.minY + ((rowHeight - 13) / 2).rounded(), width: 14, height: 13)
                    let pill = NSBezierPath(roundedRect: sw, xRadius: 3, yRadius: 3)
                    NSColor(hex: swatch.bg).setFill(); pill.fill()
                    let dot = NSBezierPath(ovalIn: NSRect(x: sw.midX - 2.6, y: sw.midY - 2.6, width: 5.2, height: 5.2))
                    NSColor(hex: swatch.accent).setFill(); dot.fill()
                    NSColor(white: 0.5, alpha: 0.5).setStroke(); pill.lineWidth = 0.8; pill.stroke()
                    textX = sw.maxX + 7
                } else if let sym = row.symbol {
                    let symColor = selected ? theme.palette.selectedText : theme.palette.secondaryText.withAlphaComponent(textAlpha)
                    let cx = headerLeft != nil ? rowRect.minX + leftColumnWidth / 2 : rowRect.minX + 14
                    SymbolImage.draw(sym, pointSize: 11, color: symColor, weight: .medium,
                                     at: NSPoint(x: cx, y: rowRect.midY))
                    textX = headerLeft != nil ? rowRect.minX + leftColumnWidth + 7 : rowRect.minX + 26
                } else if headerLeft != nil {
                    textX = rowRect.minX + leftColumnWidth + 7
                }

                // Trailing text (e.g. badge or shortcut hint)
                var trailingW: CGFloat = 0
                if let trailing = row.trailing, !trailing.isEmpty {
                    let tFg = (selected ? theme.palette.selectedSecondaryText : theme.palette.secondaryText).withAlphaComponent(textAlpha)
                    let tAttrs: [NSAttributedString.Key: Any] = [.font: theme.font(10.5), .foregroundColor: tFg]
                    let ts = (trailing as NSString).size(withAttributes: tAttrs)
                    trailingW = ceil(ts.width) + 10
                    let tx = rowRect.maxX - scrollerW - ceil(ts.width) - 7
                    ThemeRenderer.drawBaselineCentered(trailing, atX: tx, midY: rowRect.midY, attributes: tAttrs)
                }

                // Title (+ optional inline subtitle)
                let availW = max(20, rowRect.maxX - scrollerW - textX - trailingW - 6)
                let fg = (selected ? theme.palette.selectedText : theme.palette.text).withAlphaComponent(textAlpha)
                let para = NSMutableParagraphStyle()
                para.lineBreakMode = .byTruncatingTail
                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: theme.font(11.8, bold: selected),
                    .foregroundColor: fg,
                    .paragraphStyle: para,
                ]

                if let sub = row.subtitle, !sub.isEmpty, rowHeight >= 30 {
                    let titleH = (row.title as NSString).size(withAttributes: titleAttrs).height
                    (row.title as NSString).draw(
                        with: NSRect(x: textX, y: rowRect.minY + 3, width: availW, height: titleH),
                        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                        attributes: titleAttrs
                    )
                    let subFg = (selected ? theme.palette.selectedSecondaryText : theme.palette.secondaryText).withAlphaComponent(textAlpha)
                    let subAttrs: [NSAttributedString.Key: Any] = [
                        .font: theme.font(10),
                        .foregroundColor: subFg,
                        .paragraphStyle: para,
                    ]
                    (sub as NSString).draw(
                        with: NSRect(x: textX, y: rowRect.minY + 17, width: availW, height: 14),
                        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                        attributes: subAttrs
                    )
                } else {
                    let display = row.subtitle.map { "\(row.title)  \($0)" } ?? row.title
                    let attrStr = NSMutableAttributedString(string: display, attributes: titleAttrs)
                    if let sub = row.subtitle, !sub.isEmpty {
                        let subFg = (selected ? theme.palette.selectedSecondaryText : theme.palette.secondaryText).withAlphaComponent(textAlpha)
                        let nsSubRange = NSRange(location: (row.title as NSString).length + 2, length: (sub as NSString).length)
                        attrStr.addAttributes([.font: theme.font(10.5), .foregroundColor: subFg], range: nsSubRange)
                    }
                    let h = attrStr.size().height
                    attrStr.draw(
                        with: NSRect(x: textX, y: rowRect.midY - h / 2, width: availW, height: h + 1),
                        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
                    )
                }
            }
        }

        // Scrollbar thumb when needed
        if showScroller {
            let track = NSRect(x: br.maxX - 7, y: br.minY + 3, width: 4, height: br.height - 6)
            let frac = min(1, br.height / max(1, contentHeight))
            let th = max(18, track.height * frac)
            let pos = maxScroll > 0 ? scrollOffset / maxScroll : 0
            let thumb = NSRect(x: track.minX, y: track.minY + (track.height - th) * pos, width: track.width, height: th)
            theme.palette.secondaryText.withAlphaComponent(0.42).setFill()
            NSBezierPath(roundedRect: thumb, xRadius: 2, yRadius: 2).fill()
        }

        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func scrollWheel(with event: NSEvent) {
        guard maxScroll > 0 else { return }
        let delta = event.hasPreciseScrollingDeltas ? -event.scrollingDeltaY : -event.scrollingDeltaY * 14
        scrollOffset = min(max(0, scrollOffset + delta), maxScroll)
        needsDisplay = true
        onScroll?(scrollOffset)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard bodyRect.contains(p) else { return }
        let idx = Int(floor((p.y - bodyRect.minY + scrollOffset) / rowHeight))
        guard idx >= 0, idx < rows.count else { return }
        let row = rows[idx]
        guard !row.isHeader else { return }

        // Clicking inside checkbox column toggles checkbox when enabled
        if let checked = row.checked, p.x <= bodyRect.minX + leftColumnWidth {
            if isEnabled {
                onToggleCheck?(row.id, !checked)
            }
            if selectedID != row.id {
                selectedID = row.id
                onSelect?(row.id)
            }
            return
        }

        if selectedID != row.id {
            selectedID = row.id
            onSelect?(row.id)
        }
        if event.clickCount == 2 {
            onDoubleClick?(row.id)
        }
    }
}

/// Compact row of clickable accent color swatches for the Appearance inspector.
final class ThemedAccentSwatchBar: NSView {
    var theme: ThemeRenderer { didSet { needsDisplay = true } }
    var selected: AccentChoice { didSet { needsDisplay = true } }
    var isEnabled = true { didSet { needsDisplay = true } }
    var onPick: ((AccentChoice) -> Void)?

    private let choices = AccentChoice.allCases

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer, selected: AccentChoice, onPick: ((AccentChoice) -> Void)? = nil) {
        self.theme = theme
        self.selected = selected
        self.onPick = onPick
        super.init(frame: frame)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func rectFor(index i: Int) -> NSRect {
        let d: CGFloat = 17
        let gap: CGFloat = 7
        return NSRect(x: CGFloat(i) * (d + gap), y: ((bounds.height - d) / 2).rounded(), width: d, height: d)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(isEnabled ? 1.0 : 0.35)
        defer { NSGraphicsContext.restoreGraphicsState() }

        for (i, choice) in choices.enumerated() {
            let r = rectFor(index: i)
            let fill = choice.color ?? NSColor.controlAccentColor
            let circle = NSBezierPath(ovalIn: r.insetBy(dx: 1.5, dy: 1.5))
            fill.setFill()
            circle.fill()
            NSColor(white: theme.isDark ? 1 : 0, alpha: 0.25).setStroke()
            circle.lineWidth = 0.8
            circle.stroke()

            if choice == .system {
                // Subtle dot or ring to distinguish "Del sistema"
                let inner = NSBezierPath(ovalIn: r.insetBy(dx: 5.5, dy: 5.5))
                NSColor.white.withAlphaComponent(0.75).setStroke()
                inner.lineWidth = 1.2
                inner.stroke()
            }

            if choice == selected {
                let ring = NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5))
                theme.palette.text.setStroke()
                ring.lineWidth = 1.6
                ring.stroke()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        let p = convert(event.locationInWindow, from: nil)
        for (i, choice) in choices.enumerated() where rectFor(index: i).insetBy(dx: -3, dy: -3).contains(p) {
            selected = choice
            onPick?(choice)
            return
        }
    }
}
