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
    private var signature = ""
    private(set) var lastScan = Date.distantPast
    private var scanning = false

    /// Rescan at most this often when the launcher opens, and always after this long.
    static let minRescanInterval: TimeInterval = 20
    static let maxIndexAge: TimeInterval = 1800

    init() {
        commands = SystemCommands.build(reindex: { [weak self] in self?.rescan(force: true) })
        rebuildIndex()
    }

    var items: [Item] { index.items }

    private func rebuildIndex() {
        index = SearchIndex(items: apps + commands)
    }

    /// Re-scans in the background only when an app folder changed (or every 30 min).
    func rescan(force: Bool = false, completion: (() -> Void)? = nil) {
        guard !scanning, force || Date().timeIntervalSince(lastScan) > Self.minRescanInterval else { completion?(); return }
        scanning = true
        let oldSig = signature
        let stale = Date().timeIntervalSince(lastScan) > Self.maxIndexAge
        DispatchQueue.global(qos: .utility).async {
            let sig = AppScanner.signature()
            let apps: [Item]? = (force || stale || sig != oldSig) ? AppScanner.scan() : nil
            DispatchQueue.main.async {
                if let apps {
                    self.apps = apps
                    self.signature = sig
                    self.rebuildIndex()
                }
                self.lastScan = Date()
                self.scanning = false
                completion?()
            }
        }
    }

    func rescanSync() {
        apps = AppScanner.scan()
        rebuildIndex()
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
