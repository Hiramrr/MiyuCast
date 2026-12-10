import AppKit
import MiyuCore

/// The app grid ("Todas las apps"): filtering, keys and footer text. Entering the mode is
/// `showApps` in LauncherController.swift.
extension LauncherController {
    private static let appMatcher = FuzzyMatcher()

    /// Installed apps for `q`: alphabetical with an empty query, best match first otherwise.
    /// An app is also found by its other names (file name, localized names), a bit lower.
    static func filterApps(_ apps: [Item], _ q: Query) -> [Item] {
        let byName: (Item, Item) -> Bool = { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        if q.isEmpty { return apps.sorted(by: byName) }
        var scored: [(item: Item, score: Float)] = []
        for app in apps {
            var best = -Float.infinity
            for (i, text) in app.searchTexts.enumerated() {
                best = max(best, appMatcher.score(q, SearchKey(text)) - (i == 0 ? 0 : 0.15))
            }
            if best > -.infinity { scored.append((app, best)) }
        }
        return scored.sorted { a, b in a.score != b.score ? a.score > b.score : byName(a.item, b.item) }.map(\.item)
    }

    func updateAppsResults(keepSelection: Bool) {
        let q = Query(field.stringValue)
        setAppsQuery(q)
        let apps = Self.filterApps(engine.appItems, q)
        grid.setItems(apps, selected: keepSelection ? grid.selected : 0)
        if toastTimerIsIdle { root.status = appsStatusText(matchedCount: apps.count, queryEmpty: q.isEmpty) }
        updateFooterHints()
        relayout()
    }

    func appsStatusText(matchedCount: Int, queryEmpty: Bool) -> String {
        let total = engine.appCount
        if queryEmpty { return "Apps · \(total) instalada\(total == 1 ? "" : "s")" }
        if matchedCount == 0 { return "Ninguna app coincide" }
        return "\(matchedCount) de \(total) apps"
    }

    /// Keys of the grid (apps, or the `!imagen` gallery). Returns false for keys that go on to the
    /// usual handling (esc, ⌘C, ⌘,…).
    func handleGridKey(_ e: NSEvent, cmd: Bool, ctrl: Bool) -> Bool {
        let page = grid.maxVisibleRows
        switch e.keyCode {
        case KeyCode.left: grid.moveHorizontally(-1)
        case KeyCode.right: grid.moveHorizontally(1)
        case KeyCode.up: grid.moveVertically(-1)
        case KeyCode.down: grid.moveVertically(1)
        case KeyCode.pageUp: grid.moveVertically(-page)
        case KeyCode.pageDown: grid.moveVertically(page)
        case KeyCode.tab: break   // nothing to complete
        case KeyCode.enter, KeyCode.keypadEnter:
            if !e.isARepeat, let item = grid.selectedItem { open(item, reveal: cmd) }
        default:
            if ctrl, let ch = e.charactersIgnoringModifiers {
                switch ch {
                case "n", "j": grid.moveVertically(1)
                case "p", "k": grid.moveVertically(-1)
                case "b", "h": grid.moveHorizontally(-1)
                case "f", "l": grid.moveHorizontally(1)
                default: return false
                }
                return true
            }
            // ⌘1 toggles the app grid (from the gallery too, as from the search); ⌘2…⌘9 open
            // apps or pictures 2…9 on screen.
            if cmd, e.charactersIgnoringModifiers == "1" {
                if !e.isARepeat {
                    if !isAppsMode { showApps(returnToSearch: true) }
                    else if mode == .apps(returnToSearch: true) { exitSubmodeToSearch() } else { show() }
                }
                return true
            }
            if cmd, let d = e.charactersIgnoringModifiers.flatMap({ Int($0) }), d >= 2, d <= 9 {
                let i = grid.firstVisibleIndex + d - 1
                if !e.isARepeat, i < grid.items.count { open(grid.items[i], reveal: false) }
                return true
            }
            // ⌘⌫ ("forget") has no meaning here; keep it from reaching the search list.
            if cmd, e.keyCode == KeyCode.delete, field.stringValue.isEmpty { return true }
            return false
        }
        return true
    }

    /// Keys of Wikipedia's articles (`!wiki …`): ↑ ↓ open up another one, ↩ opens it in the browser.
    /// In the dictionary (`!dic …`), ⇞ ⇟ scroll the definition.
    func handleArticlesKey(_ e: NSEvent, cmd: Bool, ctrl: Bool) -> Bool {
        switch e.keyCode {
        case KeyCode.up: articles.move(-1)
        case KeyCode.down: articles.move(1)
        case KeyCode.pageUp: if articles.isSplit { articles.scrollDefinition(pages: -1) } else { articles.move(-Metrics.maxRows) }
        case KeyCode.pageDown: if articles.isSplit { articles.scrollDefinition(pages: 1) } else { articles.move(Metrics.maxRows) }
        case KeyCode.tab: break
        case KeyCode.enter, KeyCode.keypadEnter:
            if !e.isARepeat, let item = articles.selectedItem { open(item, reveal: cmd) }
        default:
            if ctrl, let ch = e.charactersIgnoringModifiers {
                switch ch {
                case "n", "j": articles.move(1)
                case "p", "k": articles.move(-1)
                default: return false
                }
                return true
            }
            if cmd, let d = e.charactersIgnoringModifiers.flatMap({ Int($0) }), d >= 2, d <= 9 {
                if !e.isARepeat, d - 1 < articles.items.count { open(articles.items[d - 1], reveal: false) }
                return true
            }
            return false
        }
        return true
    }
}
