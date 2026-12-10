import AppKit

/// A view that can take the result list's place (`AppGridView`, `ArticleListView`).
protocol ListAreaView: NSView {
    var preferredHeight: CGFloat { get }
}

extension AppGridView: ListAreaView {}
extension ArticleListView: ListAreaView {}

/// Places the search field and the result list inside the window chrome. Shared by the
/// launcher and the off-screen theme previews. Returns the height of the painted part.
enum LauncherLayout {
    @discardableResult
    /// With `grid` (the app grid, the picture gallery, Wikipedia's articles) that view takes the
    /// list's place and the list is hidden.
    static func apply(root: LauncherRootView, list: ResultsView, field: SearchField, grid: ListAreaView? = nil) -> CGFloat {
        let listH = grid?.preferredHeight ?? list.preferredHeight
        let h = Metrics.titleH + Metrics.searchH + listH + Metrics.footerH
        root.contentHeight = h
        let area = NSRect(x: 1, y: Metrics.titleH + Metrics.searchH, width: Metrics.width - 2, height: listH)
        if let grid {
            grid.frame = area
            grid.isHidden = grid.preferredHeight == 0
            list.isHidden = true
        } else {
            list.frame = area
            list.isHidden = list.visibleCount == 0
        }
        let well = root.wellRect
        // The field fills the whole well; CenteredTextFieldCell centers the text line inside it.
        let inset = root.theme.fieldInsets
        field.frame = NSRect(x: well.minX + inset.left, y: well.minY + 2, width: well.width - inset.left - inset.right, height: well.height - 4)
        root.placeholderX = field.frame.minX + 2   // the field editor's line fragment padding
        return h
    }
}
