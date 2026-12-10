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
