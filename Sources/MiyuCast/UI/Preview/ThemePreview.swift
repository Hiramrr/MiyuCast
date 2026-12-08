import AppKit

/// Draws the launcher off screen as it would look with other appearance settings, with the
/// current query and results, for the side preview shown while browsing "Tema: …" results.
enum ThemePreview {
    static func render(_ settings: Appearance.Settings, query: String, rows: [ResultsView.Row],
                       selected: Int, status: String) -> NSImage? {
        Appearance.rendering(settings) {
            let theme = Appearance.theme
            let root = LauncherRootView(frame: NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.maxHeight), theme: theme)
            let field = SearchField(theme: theme)
            let list = ResultsView(theme: theme)
            root.addSubview(list)
            root.addSubview(field)
            field.stringValue = query
            root.showsPlaceholder = query.isEmpty
            list.rows = rows
            list.selected = min(selected, max(0, rows.count - 1))
            root.status = status
            let h = LauncherLayout.apply(root: root, list: list, field: field)
            let rect = NSRect(x: 0, y: 0, width: Metrics.width, height: h)
            guard let rep = root.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
            root.cacheDisplay(in: rect, to: rep)
            let img = NSImage(size: rect.size)
            img.addRepresentation(rep)
            return img
        }
    }
}
