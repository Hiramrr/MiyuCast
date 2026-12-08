import AppKit

/// Centers the text line inside the field, for both the placeholder (drawn by the cell)
/// and typed text (drawn by the field editor, which uses the same drawing rect).
final class CenteredTextFieldCell: NSTextFieldCell {
    /// Per-font corrections measured on rendered pixels (see `ThemeRenderer.fieldDrawNudge`).
    var drawNudge: CGFloat = 0
    var editNudge: CGFloat = 0

    private func centered(_ rect: NSRect, _ nudge: CGFloat) -> NSRect {
        let f = font ?? .systemFont(ofSize: 19)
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

/// The search text field, borderless; the theme draws the well around it.
final class SearchField: NSTextField {
    private var caretColor: NSColor = .controlAccentColor

    override class var cellClass: AnyClass? {
        get { CenteredTextFieldCell.self }
        set {}
    }

    init(theme: ThemeRenderer) {
        super.init(frame: .zero)
        isBordered = false
        isBezeled = false
        drawsBackground = false
        focusRingType = .none
        usesSingleLineMode = true
        cell?.wraps = false
        cell?.isScrollable = true
        apply(theme)
    }

    /// Font, colors and centering of `theme`. While editing, the caller restarts editing so the
    /// field editor picks them up.
    func apply(_ theme: ThemeRenderer) {
        font = theme.searchFont
        textColor = theme.fieldText
        caretColor = theme.caret
        if let c = cell as? CenteredTextFieldCell {
            c.drawNudge = theme.fieldDrawNudge
            c.editNudge = theme.fieldEditNudge
        }
        (currentEditor() as? NSTextView)?.insertionPointColor = caretColor
    }
    required init?(coder: NSCoder) { fatalError() }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        (currentEditor() as? NSTextView)?.insertionPointColor = caretColor
        return ok
    }
}
