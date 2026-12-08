import AppKit

/// Launcher layout, in points. Depends on the theme (chrome) and the density/rows settings.
enum Metrics {
    static let width: CGFloat = 680
    static var titleH: CGFloat { Appearance.theme.titleBarHeight }
    static var searchH: CGFloat { Appearance.theme.searchHeight }
    static var footerH: CGFloat { Appearance.theme.footerHeight }
    static var radius: CGFloat { Appearance.theme.cornerRadius }
    static var rowH: CGFloat { Appearance.settings.density.rowHeight }
    static var maxRows: Int { Appearance.settings.visibleRows }
    static var maxHeight: CGFloat { titleH + searchH + CGFloat(maxRows) * rowH + footerH }
}
