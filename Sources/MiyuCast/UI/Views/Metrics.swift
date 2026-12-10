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
    /// Height of a section label ("AGENTES · T3 CODE") drawn above a group of rows.
    static let sectionHeaderH: CGFloat = 22
    /// The list shows at most this many section headers at once; the window's backing height
    /// reserves room for them so it never has to grow.
    static let maxSectionHeaders = 2
    /// Room between the search area and the footer: the longest list, or the app grid.
    static var listAreaMaxH: CGFloat { CGFloat(maxRows) * rowH + CGFloat(maxSectionHeaders) * sectionHeaderH }
    static var maxHeight: CGFloat { titleH + searchH + listAreaMaxH + footerH }
}
