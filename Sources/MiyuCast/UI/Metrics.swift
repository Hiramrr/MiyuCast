import AppKit

/// Launcher layout, in points.
enum Metrics {
    static let width: CGFloat = 680
    static let titleH: CGFloat = 26
    static let searchH: CGFloat = 62
    static let rowH: CGFloat = 46
    static let footerH: CGFloat = 30
    static let maxRows = 8
    static let radius: CGFloat = 11
    static let maxHeight = titleH + searchH + CGFloat(maxRows) * rowH + footerH
}
