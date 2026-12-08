import AppKit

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
