import AppKit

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
