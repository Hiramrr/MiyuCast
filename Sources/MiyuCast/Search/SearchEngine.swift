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

    /// Rescan at most this often when the launcher opens, and always after this long.
    static let minRescanInterval: TimeInterval = 20
    static let maxIndexAge: TimeInterval = 1800

    init() {
        commands = SystemCommands.build(reindex: { [weak self] in self?.rescan(force: true) })
        refreshRemembered()
        importLegacyHistory()
    }

    private func importLegacyHistory() {
        let ids = frecency.recordedIDs
        let known = Set(frecency.rememberedItems.map(\.id))
        WorkQueues.maintenance.async {   // one-off, nobody waits for it
            let found = RememberedItems.fromLegacyHistory(ids: ids, known: known)
            guard !found.isEmpty else { return }
            DispatchQueue.main.async {
                found.forEach(self.frecency.remember)
                self.frecency.saveIfNeeded()
                self.refreshRemembered()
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
        guard item.kind.remembers else { return }
        frecency.record(id: item.id, query: query)
        if let r = RememberedItems.record(for: item, query: query) { frecency.remember(r) }
        refreshRemembered()   // new item, and frecency changed the order
    }

    func hasHistory(_ item: Item) -> Bool { frecency.hasHistory(item.id) }

    /// The user removed `item` from "most used".
    func forget(_ item: Item) {
        frecency.forget(item.id)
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
        guard !scanning, force || Date().timeIntervalSince(lastScan) > Self.minRescanInterval else { completion?(); return }
        scanning = true
        let oldSig = signature
        let stale = Date().timeIntervalSince(lastScan) > Self.maxIndexAge
        let rememberedNow = frecency.rememberedItems
        WorkQueues.catalog.async {   // keeps results fresh; the user never waits for it
            let sig = AppScanner.signature()
            let apps: [Item]? = (force || stale || sig != oldSig) ? AppScanner.scan() : nil
            let gone = RememberedItems.missing(rememberedNow)
            DispatchQueue.main.async {
                if let apps {
                    self.apps = apps
                    self.signature = sig
                }
                gone.forEach(self.frecency.forget)
                if apps != nil || !gone.isEmpty { self.refreshRemembered() }
                self.lastScan = Date()
                self.scanning = false
                completion?()
            }
        }
    }

    func rescanSync() {
        apps = AppScanner.scan()
        refreshRemembered()
        lastScan = Date()
    }

    func recents(_ n: Int) -> [Item] {
        ranker.recents(n, in: index, frecency: frecency)
    }

    /// Typically well under 1 µs per keystroke.
    func rank(_ q: Query, limit: Int = 30) -> [Item] {
        ranker.rank(q, in: index, frecency: frecency, limit: limit)
    }

    func highlight(_ q: Query, _ item: Item) -> Set<Int> {
        ranker.highlight(q, item, in: index)
    }
}
