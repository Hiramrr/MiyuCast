import AppKit
import ImageIO
import MiyuCore

/// `!wiki …`: the articles as result rows, with the selected one opened up right under its row:
/// the article's picture and its first paragraphs, so they can be read without leaving the
/// launcher. The other rows stay compact. Custom-drawn like `ResultsView`, with the same row
/// drawer and the theme's selection.
///
/// `!dic …` (`isSplit`): the words in a column on the left and the selected one's definition
/// on the right, with its own scrolling (wheel over it, or ⇞ ⇟).
final class ArticleListView: NSView {
    /// What opens up under a row: the picture (a local file) and the article's first paragraphs.
    struct Body {
        let image: String?
        let text: String
        /// The dictionary the definition comes from (split layout).
        var source: String? = nil
    }

    private static let imageSide: CGFloat = 150
    private static let bodyPad: CGFloat = 8
    private static let maxBodyH: CGFloat = imageSide + 2 * bodyPad + 6

    private(set) var items: [Item] = []
    private var offset: CGFloat = 0
    var selected = 0 {
        didSet {
            guard selected != oldValue else { return }
            definitionOffset = 0
            ensureVisible()
            needsDisplay = true
            onSelectionChange?()
        }
    }
    var theme: ThemeRenderer { didSet { splitHeight = nil; needsDisplay = true } }
    /// `!dic …`: the words on the left, the selected one's definition on the right.
    var isSplit = false {
        didSet { if isSplit != oldValue { splitHeight = nil; definitionOffset = 0; needsDisplay = true } }
    }
    /// The body of an item, nil for rows that don't open up (the "search on Wikipedia" one).
    var body: ((Item) -> Body?)?
    var onOpen: ((Item) -> Void)?
    var onSelectionChange: (() -> Void)?
    var onContextMenu: ((Item) -> NSMenu?)?
    /// Pictures of the current results, decoded once at display size.
    private var images: [String: NSImage] = [:]
    private var bodyHeights: [Int: CGFloat] = [:]
    /// Split layout: how far the definition is scrolled, and the height that fits the longest one.
    private var definitionOffset: CGFloat = 0
    private var splitHeight: CGFloat?

    init(theme: ThemeRenderer) {
        self.theme = theme
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { theme.listIsOpaque }

    var selectedItem: Item? { selected >= 0 && selected < items.count ? items[selected] : nil }
    var preferredHeight: CGFloat {
        if items.isEmpty { return 0 }
        return isSplit ? splitPreferredHeight : min(Metrics.listAreaMaxH, totalHeight)
    }

    func setItems(_ newItems: [Item], selected newSelected: Int = 0) {
        items = newItems
        images = [:]
        bodyHeights = [:]
        offset = 0
        definitionOffset = 0
        splitHeight = nil
        let clamped = newItems.isEmpty ? 0 : max(0, min(newSelected, newItems.count - 1))
        if clamped != selected { selected = clamped } else { ensureVisible(); onSelectionChange?() }
        needsDisplay = true
    }

    func clear() {
        items = []
        images = [:]
        bodyHeights = [:]
        offset = 0
        definitionOffset = 0
        splitHeight = nil
        selected = 0
    }

    func move(_ d: Int) {
        guard !items.isEmpty else { return }
        selected = max(0, min(items.count - 1, selected + d))
    }

    // MARK: - Layout

    private var rowH: CGFloat { Metrics.rowH }
    private var viewH: CGFloat { bounds.height > 0 ? bounds.height : preferredHeight }
    private var scrollable: Bool { totalHeight > Metrics.listAreaMaxH + 0.5 }
    private var fullWidth: CGFloat { bounds.width > 0 ? bounds.width : Metrics.width - 2 }
    private var contentWidth: CGFloat { fullWidth - (scrollable ? theme.scrollerReserve : 0) }

    /// Where the text of a row starts (after the row's icon), so the body lines up under the title.
    private var textX: CGFloat { Appearance.settings.density == .compact ? 45 : 59 }

    /// Only the selected row opens up; text without a picture takes just the lines it needs.
    private func bodyHeight(_ i: Int) -> CGFloat {
        guard !isSplit, i == selected, i < items.count else { return 0 }
        if let cached = bodyHeights[i] { return cached }
        var h: CGFloat = 0
        if let b = body?(items[i]) {
            // Measured as if the scroller were there: whether it is depends on this very height.
            let width = textWidth(for: b, contentWidth: fullWidth - theme.scrollerReserve)
            h = b.image != nil ? Self.maxBodyH
                : min(Self.maxBodyH, ceil(measure(b.text, width: width)) + 2 * Self.bodyPad + 4)
        }
        bodyHeights[i] = h
        return h
    }

    private var totalHeight: CGFloat { CGFloat(items.count) * rowH + bodyHeight(selected) }

    private func rowY(_ i: Int) -> CGFloat { CGFloat(i) * rowH + (i > selected ? bodyHeight(selected) : 0) }

    private func ensureVisible() {
        guard !items.isEmpty else { offset = 0; return }
        let top = rowY(selected), bottom = top + rowH + bodyHeight(selected)
        if top < offset { offset = top }
        if bottom > offset + viewH { offset = min(top, bottom - viewH) }
        clampOffset()
    }

    private func clampOffset() {
        offset = max(0, min(offset, max(0, totalHeight - viewH)))
    }

    private func index(at y: CGFloat) -> Int? {
        let yy = y + offset
        for i in items.indices where yy >= rowY(i) && yy < rowY(i) + rowH + bodyHeight(i) { return i }
        return nil
    }

    // MARK: - Drawing

    private var bodyAttributes: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 2
        p.lineBreakMode = .byWordWrapping
        var a = theme.titleAttributes(size: 12.5, selected: false)
        a[.paragraphStyle] = p
        return a
    }

    private func textWidth(for b: Body, contentWidth: CGFloat? = nil) -> CGFloat {
        (contentWidth ?? self.contentWidth) - 16 - textX - (b.image != nil ? Self.imageSide + 14 : 0)
    }

    private func measure(_ text: String, width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        return (text as NSString).boundingRect(with: NSSize(width: width, height: 10_000),
                                               options: [.usesLineFragmentOrigin], attributes: bodyAttributes).height
    }

    private func textRect(for b: Body, in body: NSRect) -> NSRect {
        let x = textX + (b.image != nil ? Self.imageSide + 14 : 0)
        return NSRect(x: x, y: body.minY + Self.bodyPad, width: textWidth(for: b), height: body.height - 2 * Self.bodyPad)
    }

    override func draw(_ dirtyRect: NSRect) {
        if isSplit { drawSplit(dirtyRect); return }
        let w = bounds.width
        let drawer = ResultRowDrawer(theme: theme, compact: Appearance.settings.density == .compact)
        for i in items.indices {
            let y = rowY(i) - offset
            let bh = bodyHeight(i)
            guard y + rowH + bh > 0, y < bounds.height else { continue }
            let full = NSRect(x: 0, y: y, width: w, height: rowH)
            let content = NSRect(x: 0, y: y, width: contentWidth, height: rowH)
            let sel = i == selected
            theme.drawRowBackground(full: full, content: content, index: i, selected: sel)
            drawer.draw(items[i], highlight: [], selected: sel, visualIndex: 99, in: content)
            if bh > 0, let b = body?(items[i]) {
                let area = NSRect(x: 0, y: y + rowH, width: w, height: bh)
                if theme.listIsOpaque { theme.drawRowBackground(full: area, content: .zero, index: i, selected: false) }
                drawBody(b, in: area)
            }
        }
        if dirtyRect.minY < 6 { theme.drawListEdge(width: w) }
        if scrollable {
            let maxOffset = totalHeight - viewH
            theme.drawScroller(in: bounds, fraction: viewH / totalHeight, position: maxOffset > 0 ? offset / maxOffset : 0)
        }
    }

    private func drawBody(_ b: Body, in area: NSRect) {
        if let path = b.image, let img = image(path) {
            let box = NSRect(x: textX, y: area.minY + Self.bodyPad, width: Self.imageSide, height: Self.imageSide)
            PhotoFrame.draw(img, in: box, frame: 3)
        }
        let r = textRect(for: b, in: area)
        (b.text as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: bodyAttributes)
    }

    private func image(_ path: String) -> NSImage? {
        if let img = images[path] { return img }
        let maxPx = Int(Self.imageSide * (window?.backingScaleFactor ?? 2))
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPx,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        images[path] = img
        return img
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if isSplit, p.x >= Self.splitColumnW {
            if event.clickCount >= 2, let item = selectedItem { onOpen?(item) }
            return
        }
        guard let i = index(at: p.y) else { return }
        selected = i
        if event.clickCount >= 2 { onOpen?(items[i]) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let i = index(at: convert(event.locationInWindow, from: nil).y) else { return nil }
        selected = i
        return onContextMenu?(items[i])
    }

    override func scrollWheel(with event: NSEvent) {
        if isSplit, convert(event.locationInWindow, from: nil).x >= Self.splitColumnW {
            scrollDefinition(by: -event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : rowH / 2))
            return
        }
        guard scrollable else { return }
        offset -= event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : rowH / 2)
        clampOffset()
        needsDisplay = true
    }

    // MARK: - Split layout (dictionary)

    static let splitColumnW: CGFloat = 220
    private static let definitionPadX: CGFloat = 24
    private static let definitionTop: CGFloat = 16
    private static let definitionHeaderH: CGFloat = 62

    private var definitionRect: NSRect {
        let x = Self.splitColumnW + 1
        return NSRect(x: x, y: 0, width: fullWidth - x, height: viewH)
    }

    /// From the width alone: the height (`viewH`) is measured with it.
    private var definitionTextWidth: CGFloat {
        fullWidth - Self.splitColumnW - 1 - 2 * Self.definitionPadX - theme.scrollerReserve
    }

    /// Everything the right side draws for `b`, from the top of the header to the end of the text.
    private func definitionContentHeight(_ b: Body) -> CGFloat {
        let h = definitionText(b.text).boundingRect(with: NSSize(width: definitionTextWidth, height: 100_000),
                                                    options: [.usesLineFragmentOrigin]).height
        return Self.definitionTop + Self.definitionHeaderH + ceil(h) + 18
    }

    /// Tall enough for the longest definition (up to the list's room), so moving between words
    /// doesn't make the window jump.
    private var splitPreferredHeight: CGFloat {
        if let splitHeight { return splitHeight }
        let tallest = items.compactMap { body?($0) }.map(definitionContentHeight).max() ?? 0
        let h = min(Metrics.listAreaMaxH, max(CGFloat(items.count) * rowH, tallest, 4 * rowH))
        splitHeight = h
        return h
    }

    private var maxDefinitionOffset: CGFloat {
        guard let b = selectedItem.flatMap({ body?($0) }) else { return 0 }
        return max(0, definitionContentHeight(b) - viewH)
    }

    func scrollDefinition(pages: Int) {
        scrollDefinition(by: CGFloat(pages) * max(rowH, viewH - 3 * rowH))
    }

    private func scrollDefinition(by dy: CGFloat) {
        let new = max(0, min(definitionOffset + dy, maxDefinitionOffset))
        guard new != definitionOffset else { return }
        definitionOffset = new
        setNeedsDisplay(definitionRect)
    }

    private static let partOfSpeech = try! NSRegularExpression(pattern:
        #"^((?:verbo|nombre|adjetivo|adverbio|pronombre|preposición|conjunción|interjección|artículo|noun|verb|adjective|adverb|pronoun|preposition|conjunction|exclamation)\b[^\p{Lu}\[¿¡]*?)(?=\s+[\p{Lu}\[¿¡]|$)"#)
    private static let sense = try! NSRegularExpression(pattern: #"^(\d{1,2})\s+(.*)$"#)
    private static let section = try! NSRegularExpression(pattern: #"^(\p{Lu}{4,}(?: \p{Lu}{4,})*)\s+(.*)$"#)

    /// The definition, styled: the sense numbers hanging on the left, the part of speech in
    /// italics, the etymology and other sections smaller under a spaced label.
    private func definitionText(_ text: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let p = theme.palette
        let base = theme.font(13.5)
        let italic = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        let ink: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: p.text]
        let dim: [NSAttributedString.Key: Any] = [.font: theme.font(12.5), .foregroundColor: p.secondaryText]
        func style(before: CGFloat, indent: CGFloat = 0) -> NSParagraphStyle {
            let ps = NSMutableParagraphStyle()
            ps.lineSpacing = 2.5
            ps.paragraphSpacingBefore = before
            if indent > 0 {
                ps.tabStops = [NSTextTab(textAlignment: .left, location: indent)]
                ps.headIndent = indent
            }
            return ps
        }
        func groups(_ re: NSRegularExpression, _ line: String) -> [String]? {
            let ns = line as NSString
            guard let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
            return (1..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        }
        for (i, raw) in text.split(separator: "\n").enumerated() {
            let line = String(raw)
            let first = i == 0
            let start = out.length
            if let g = groups(Self.sense, line) {
                out.append(NSAttributedString(string: g[0] + "\t", attributes: [.font: theme.font(12.5, bold: true), .foregroundColor: p.secondaryText]))
                out.append(NSAttributedString(string: g[1], attributes: ink))
                out.addAttribute(.paragraphStyle, value: style(before: first ? 0 : 6, indent: 22), range: NSRange(location: start, length: out.length - start))
            } else if let g = groups(Self.section, line), g[0].count >= 4 {
                var label = dim
                label[.font] = theme.font(10.5, bold: true)
                label[.kern] = 0.8
                out.append(NSAttributedString(string: g[0] + "  ", attributes: label))
                out.append(NSAttributedString(string: g[1], attributes: dim))
                out.addAttribute(.paragraphStyle, value: style(before: first ? 0 : 14), range: NSRange(location: start, length: out.length - start))
            } else if let g = groups(Self.partOfSpeech, line) {
                out.append(NSAttributedString(string: g[0], attributes: [.font: italic, .foregroundColor: p.secondaryText]))
                let rest = String(line.dropFirst(g[0].count)).trimmingCharacters(in: .whitespaces)
                if !rest.isEmpty { out.append(NSAttributedString(string: "\n" + rest, attributes: ink)) }
                out.addAttribute(.paragraphStyle, value: style(before: first ? 0 : 14), range: NSRange(location: start, length: out.length - start))
                if !rest.isEmpty {
                    let restStart = start + (g[0] as NSString).length + 1
                    out.addAttribute(.paragraphStyle, value: style(before: 4), range: NSRange(location: restStart, length: out.length - restStart))
                }
            } else {
                out.append(NSAttributedString(string: line, attributes: ink))
                out.addAttribute(.paragraphStyle, value: style(before: first ? 0 : 6), range: NSRange(location: start, length: out.length - start))
            }
            out.append(NSAttributedString(string: "\n", attributes: ink))
        }
        if out.length > 0 { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    private func drawSplit(_ dirtyRect: NSRect) {
        let colW = Self.splitColumnW
        let h = bounds.height
        // Left: the words.
        let listH = max(h, CGFloat(items.count) * rowH)
        var i = 0
        while CGFloat(i) * rowH - offset < listH {
            let r = NSRect(x: 0, y: CGFloat(i) * rowH - offset, width: colW, height: rowH)
            if r.maxY > 0 {
                if i < items.count {
                    theme.drawRowBackground(full: r, content: r, index: i, selected: i == selected)
                    drawWord(items[i], selected: i == selected, in: r)
                } else if theme.listIsOpaque {
                    theme.drawRowBackground(full: r, content: .zero, index: i, selected: false)
                } else { break }
            }
            i += 1
        }
        // Right: the definition.
        let area = definitionRect
        if theme.listIsOpaque { theme.drawRowBackground(full: area, content: .zero, index: 0, selected: false) }
        theme.palette.separator.setFill()
        NSRect(x: colW, y: 0, width: 1, height: h).fill()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: area).addClip()
        if let item = selectedItem { drawDefinition(item, in: area) }
        NSGraphicsContext.restoreGraphicsState()
        if dirtyRect.minY < 6 { theme.drawListEdge(width: bounds.width) }
        let maxOffset = maxDefinitionOffset
        if maxOffset > 0 {
            theme.drawScroller(in: area, fraction: area.height / (area.height + maxOffset),
                               position: definitionOffset / maxOffset)
        }
    }

    private func drawWord(_ item: Item, selected sel: Bool, in r: NSRect) {
        let ps = NSMutableParagraphStyle()
        ps.lineBreakMode = .byTruncatingTail
        var title = theme.titleAttributes(size: 15, selected: sel)
        title[.paragraphStyle] = ps
        var sub = theme.subtitleAttributes(size: 11.5, selected: sel)
        sub[.paragraphStyle] = ps
        let x: CGFloat = 22, w = r.width - x - 14
        // The row that opens Diccionario ("Buscar «…» en Diccionario" doesn't fit the column).
        let isMore = body?(item) == nil
        let titleText = isMore ? "Ver en Diccionario" : item.title
        let subtitleText = isMore ? "La entrada completa" : item.subtitle
        let compact = Appearance.settings.density == .compact
        if compact || subtitleText.isEmpty {
            ThemeRenderer.drawBaselineCentered(titleText, atX: x, midY: r.midY, attributes: title)
            return
        }
        (titleText as NSString).draw(with: NSRect(x: x, y: r.midY - 18, width: w, height: 20),
                                      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: title)
        (subtitleText as NSString).draw(with: NSRect(x: x, y: r.midY + 2, width: w, height: 16),
                                         options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: sub)
    }

    private func drawDefinition(_ item: Item, in area: NSRect) {
        let p = theme.palette
        let x = area.minX + Self.definitionPadX
        let w = definitionTextWidth
        guard let b = body?(item) else {
            // The row that opens Diccionario: say so instead of leaving the side empty.
            let hint = NSAttributedString(string: "↩ abre la entrada completa en Diccionario",
                                          attributes: [.font: theme.font(13), .foregroundColor: p.secondaryText])
            let size = hint.size()
            hint.draw(at: NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2))
            return
        }
        var y = Self.definitionTop - definitionOffset
        let head: [NSAttributedString.Key: Any] = [.font: theme.font(24, bold: true), .foregroundColor: p.text]
        (item.title as NSString).draw(with: NSRect(x: x, y: y, width: w, height: 32),
                                      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: head)
        if let source = b.source {
            let ps = NSMutableParagraphStyle()
            ps.lineBreakMode = .byTruncatingTail
            (source as NSString).draw(with: NSRect(x: x, y: y + 33, width: w, height: 16),
                                      options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                      attributes: [.font: theme.font(11.5), .foregroundColor: p.secondaryText, .paragraphStyle: ps])
        }
        p.separator.setFill()
        NSRect(x: x, y: y + 54, width: w, height: 1).fill()
        y += Self.definitionHeaderH
        let text = definitionText(b.text)
        text.draw(with: NSRect(x: x, y: y, width: w, height: 100_000), options: [.usesLineFragmentOrigin])
    }
}
