import AppKit
import CoreServices

/// Searches files through the Spotlight index (already maintained by macOS, so MiyuCast
/// keeps no file index in RAM). Uses the low-level MDQuery API with a hard result cap,
/// word-prefix matching (served straight from the index) and re-ranks with the fuzzy scorer.
final class FileSearcher {
    private let queue = DispatchQueue(label: "miyucast.files", qos: .userInitiated)
    private let matcher = FuzzyMatcher()   // only touched on `queue`
    private var generation = 0

    func cancel() { generation += 1 }

    func search(_ text: String, limit: Int = 6, completion: @escaping ([Item]) -> Void) {
        generation += 1
        let gen = generation
        let tokens = text.split(separator: " ").map { tok -> String in
            var t = String(tok)
            for ch in ["\\", "\"", "*", "?"] { t = t.replacingOccurrences(of: ch, with: ch == "\\" ? "\\\\" : "\\" + ch) }
            return t
        }.filter { !$0.isEmpty }
        guard !tokens.isEmpty else { completion([]); return }

        queue.async { [weak self] in
            guard let self else { return }
            // Bail out early if the user kept typing.
            var stale = false
            DispatchQueue.main.sync { stale = gen != self.generation }
            if stale { return }

            let clauses = tokens.map { "kMDItemFSName == \"\($0)*\"cdw" }
            let qs = "(" + clauses.joined(separator: " && ") + ")"
                + " && kMDItemContentType != \"com.apple.application-bundle\""
                + " && kMDItemSupportFileType != \"MDSystemFile\""
            guard let mdq = MDQueryCreate(kCFAllocatorDefault, qs as CFString, nil, nil) else { return }
            MDQuerySetMaxCount(mdq, 80)
            MDQuerySetSearchScope(mdq, [kMDQueryScopeHome as String] as CFArray, 0)
            MDQueryExecute(mdq, CFOptionFlags(kMDQuerySynchronous.rawValue))

            let q = Query(text)
            let now = Date().timeIntervalSince1970
            var top = TopK<(String, Bool)>(limit)
            let count = MDQueryGetResultCount(mdq)
            for i in 0..<count {
                guard let raw = MDQueryGetResultAtIndex(mdq, i) else { continue }
                let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
                guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String else { continue }
                if path.contains("/Library/") || path.contains("/.") || path.contains("/node_modules/") || path.hasSuffix(".app") { continue }
                let name = (path as NSString).lastPathComponent
                var s = self.matcher.score(q, SearchKey(name))
                if s == -.infinity { s = -1 }
                if let used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date {
                    let days = (now - used.timeIntervalSince1970) / 86400
                    s += days < 2 ? 0.8 : days < 14 ? 0.5 : days < 90 ? 0.2 : 0
                }
                let type = MDItemCopyAttribute(item, kMDItemContentType) as? String
                s -= Float(path.count) * 0.002   // shallower paths first
                top.add(s, (path, type == "public.folder"))
            }
            let items = top.items.map { entry -> Item in
                let (path, isDir) = entry.value
                let url = URL(fileURLWithPath: path)
                let parent = (path as NSString).deletingLastPathComponent
                return Item(id: path, title: url.lastPathComponent, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                            kind: isDir ? .folder : .file, icon: isDir ? .file(path) : .thumbnail(path), action: .open(url), path: path)
            }
            DispatchQueue.main.async {
                if gen == self.generation { completion(items) }
            }
        }
    }
}

final class SearchEngine {
    private(set) var items: [Item] = []
    private var byID: [String: Item] = [:]
    let frecency = Frecency()
    private let matcher = FuzzyMatcher()
    private(set) var lastScan = Date.distantPast
    private var scanning = false

    init() {
        setItems(SystemCommands.build(reindex: { [weak self] in self?.rescan(force: true) }), apps: [])
    }

    private var commands: [Item] = []

    private func setItems(_ cmds: [Item], apps: [Item]) {
        if !cmds.isEmpty { commands = cmds }
        items = apps + commands
        byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private var signature = ""

    /// Re-scans in the background only when an app folder changed (or every 30 min).
    func rescan(force: Bool = false, completion: (() -> Void)? = nil) {
        guard !scanning, force || Date().timeIntervalSince(lastScan) > 20 else { completion?(); return }
        scanning = true
        let oldSig = signature
        let stale = Date().timeIntervalSince(lastScan) > 1800
        DispatchQueue.global(qos: .utility).async {
            let sig = AppScanner.signature()
            let apps: [Item]? = (force || stale || sig != oldSig) ? AppScanner.scan() : nil
            DispatchQueue.main.async {
                if let apps { self.setItems([], apps: apps); self.signature = sig }
                self.lastScan = Date()
                self.scanning = false
                completion?()
            }
        }
    }

    func rescanSync() {
        setItems([], apps: AppScanner.scan())
        lastScan = Date()
    }

    func recents(_ n: Int) -> [Item] {
        frecency.top(n * 2).compactMap { byID[$0] }.prefix(n).map { $0 }
    }

    /// Ranks apps + commands + settings. Runs on the main thread; typically well under 0.1 ms.
    func rank(_ q: Query, limit: Int = 30) -> [Item] {
        var top = TopK<Item>(limit)
        for item in items {
            var best = -Float.infinity
            for (k, key) in item.keys.enumerated() {
                var s = matcher.score(q, key)
                if s == -.infinity { continue }
                if k > 0 { s -= 0.15 }
                if s > best { best = s }
            }
            if best == -.infinity { continue }
            best += item.kind.weight + frecency.boost(item.id) + frecency.learnedBoost(q.normalized, item.id)
            top.add(best, item)
        }
        return top.items.map(\.value)
    }

    /// Positions (indices into `title` Characters) to highlight.
    func highlight(_ q: Query, _ item: Item) -> Set<Int> {
        guard !q.isEmpty, let key = item.keys.first, matcher.score(q, key) > -.infinity else { return [] }
        var bytes = Set<Int>()
        for t in q.tokens { bytes.formUnion(matcher.positions(t, key)) }
        var out = Set<Int>()
        var off = 0
        for (ci, ch) in item.title.enumerated() {
            let len = Fuzzy.fold(String(ch)).utf8.count
            for b in off..<(off + len) where bytes.contains(b) { out.insert(ci); break }
            off += len
            if off >= Fuzzy.maxLen { break }
        }
        return out
    }
}
