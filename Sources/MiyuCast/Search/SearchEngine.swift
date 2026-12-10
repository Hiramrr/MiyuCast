import Foundation
import MiyuCore

/// Owns what is searchable in memory (apps + commands + settings) and keeps it fresh.
/// Ranking itself lives in MiyuCore's `Ranker`. Main thread only.
final class SearchEngine {
    private(set) var index = SearchIndex(items: [])
    let frecency = Frecency()
    private let ranker = Ranker()
    private var apps: [Item] = []
    private var commands: [Item] = []
    /// Files, folders, links and web searches the user opened, rebuilt from Frecency.
    private var remembered: [Item] = []
    private var signature = ""
    private(set) var lastScan = Date.distantPast
    private var scanning = false
    private var pendingForcedRescan = false
    var onOpenSettings: (() -> Void)?

    /// Rescan at most this often when the launcher opens, and always after this long.
    static let minRescanInterval: TimeInterval = 20
    static let maxIndexAge: TimeInterval = 1800

    init() {
        let sig = AppScanner.signature()
        if let cached = AppCatalogCache.load(matching: sig) {
            apps = cached.items
            signature = sig
            lastScan = cached.savedAt
        }
        reloadCommands()
        importLegacyHistory()
    }

    func reloadCommands() {
        commands = SystemCommands.build(
            reindex: { [weak self] in self?.rescan(force: true) },
            openSettings: { [weak self] in self?.onOpenSettings?() }
        )
        refreshRemembered()
    }

    var appCount: Int { apps.count }
    /// Installed apps, for the app grid.
    var appItems: [Item] { apps }
    var rememberedList: [Item] { remembered }

    private func importLegacyHistory() {
        let ids = frecency.recordedIDs
        let known = Set(frecency.rememberedItems.map(\.id))
        WorkQueues.maintenance.async {   // one-off, nobody waits for it
            let found = RememberedItems.fromLegacyHistory(ids: ids, known: known)
            guard !found.isEmpty else { return }
            DispatchQueue.main.async {
                var changed = false
                for item in found where self.frecency.hasHistory(item.id) {
                    if self.frecency.remember(item) { changed = true }
                }
                self.frecency.saveIfNeeded()
                if changed { self.refreshRemembered() }
            }
        }
    }

    var items: [Item] { index.items }

    private func rebuildIndex() {
        index = SearchIndex(items: apps + commands + remembered)
    }

    private func refreshRemembered() {
        remembered = frecency.rememberedItems.compactMap(RememberedItems.item(from:))
        rebuildIndex()
    }

    /// The user opened `item` after typing `query`: learn from it. Files, links and web
    /// searches join the in-memory index, so next time they show up instantly.
    func record(_ item: Item, query: String) {
        guard Preferences.learningEnabled, item.kind.remembers else { return }
        frecency.record(id: item.id, query: query)
        if let r = RememberedItems.record(for: item, query: query) {
            let added = frecency.remember(r)
            // Only rebuild the search index when the remembered set changed (or could evict at cap).
            if added || frecency.rememberedCount > Frecency.maxRemembered {
                refreshRemembered()
            }
        }
    }

    func hasHistory(_ item: Item) -> Bool { frecency.hasHistory(item.id) }

    /// The user removed `item` from "most used".
    func forget(_ item: Item) {
        forget(id: item.id)
    }

    func forget(id: String) {
        frecency.forget(id)
        frecency.saveIfNeeded()
        refreshRemembered()
    }

    func forgetAll() {
        frecency.forgetAll()
        frecency.saveIfNeeded()
        refreshRemembered()
    }

    /// Re-scans in the background only when an app folder changed (or every 30 min).
    func rescan(force: Bool = false, completion: (() -> Void)? = nil) {
        if scanning {
            if force { pendingForcedRescan = true }
            completion?()
            return
        }
        guard force || Date().timeIntervalSince(lastScan) > Self.minRescanInterval else { completion?(); return }
        scanning = true
        let oldSig = signature
        let stale = Date().timeIntervalSince(lastScan) > Self.maxIndexAge
        let rememberedNow = frecency.rememberedItems
        let urgent = force || apps.isEmpty
        WorkQueues.runCatalog(urgent: urgent) {
            let sig = AppScanner.signature()
            let apps: [Item]?
            if force || stale || sig != oldSig {
                let scanned = AppScanner.scan()
                // Disk cache persistence is pure housekeeping: write it at .background QoS
                // without delaying delivery of the scanned apps to the UI.
                WorkQueues.maintenance.async { AppCatalogCache.save(scanned, signature: sig) }
                apps = scanned
            } else {
                apps = nil
            }
            let gone = RememberedItems.missing(rememberedNow)
            DispatchQueue.main.async {
                if let apps {
                    self.apps = apps
                    self.signature = sig
                }
                gone.forEach(self.frecency.forget)
                if !gone.isEmpty { self.frecency.saveIfNeeded() }
                if apps != nil || !gone.isEmpty { self.refreshRemembered() }
                self.lastScan = Date()
                self.scanning = false
                let rerun = self.pendingForcedRescan
                self.pendingForcedRescan = false
                completion?()
                if rerun { self.rescan(force: true) }
            }
        }
    }

    func rescanSync() {
        apps = AppScanner.scan()
        signature = AppScanner.signature()
        refreshRemembered()
        lastScan = Date()
    }

    func recents(_ n: Int) -> [Item] {
        ranker.recents(n, in: index, frecency: frecency)
    }

    /// Typically well under 1 µs per keystroke. Themes ("Tema: Terminal"…) only show when the
    /// query asks for them by name ("tema", "temas", "theme"), so "terminal" finds the app alone.
    func rank(_ q: Query, limit: Int = 30) -> [Item] {
        if AppearanceCommands.queryAsksForThemes(q.normalized) {
            return ranker.rank(q, in: index, frecency: frecency, limit: limit)
        }
        let ranked = ranker.rank(q, in: index, frecency: frecency, limit: limit + AppearanceCommands.themeCount)
        return Array(ranked.lazy.filter { !AppearanceCommands.isTheme($0) }.prefix(limit))
    }

    /// Items the user opened before after typing exactly this query.
    func learnedIDs(for q: Query) -> Set<String> {
        Set(frecency.picks(for: q.normalized).map { Array($0.keys) } ?? [])
    }

    func highlight(_ q: Query, _ item: Item) -> Set<Int> {
        ranker.highlight(q, item, in: index)
    }
}
