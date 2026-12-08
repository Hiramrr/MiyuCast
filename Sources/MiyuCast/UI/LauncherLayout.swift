import AppKit

/// Places the search field and the result list inside the window chrome. Shared by the
/// launcher and the off-screen theme previews. Returns the height of the painted part.
enum LauncherLayout {
    @discardableResult
    static func apply(root: LauncherRootView, list: ResultsView, field: SearchField) -> CGFloat {
        let rows = list.visibleCount
        let listH = CGFloat(rows) * Metrics.rowH
        let h = Metrics.titleH + Metrics.searchH + listH + Metrics.footerH
        root.contentHeight = h
        list.frame = NSRect(x: 1, y: Metrics.titleH + Metrics.searchH, width: Metrics.width - 2, height: listH)
        list.isHidden = rows == 0
        let well = root.wellRect
        // The field fills the whole well; CenteredTextFieldCell centers the text line inside it.
        let inset = root.theme.fieldInsets
        field.frame = NSRect(x: well.minX + inset.left, y: well.minY + 2, width: well.width - inset.left - inset.right, height: well.height - 4)
        root.placeholderX = field.frame.minX + 2   // the field editor's line fragment padding
        return h
    }
}
