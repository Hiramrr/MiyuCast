import CoreServices
import Foundation
import MiyuCore
import os

/// Searches files through the Spotlight index (already maintained by macOS, so MiyuCast
/// keeps no file index in RAM). Uses the low-level MDQuery API with word-prefix matching
/// (served straight from the index) and re-ranks every match with the fuzzy scorer.
final class FileSearcher {
    private let queue = WorkQueues.spotlight
    private let matcher = FuzzyMatcher()   // only touched on `queue`
    /// Bumped on the main thread at every keystroke, read from `queue` to drop stale searches.
    /// An unfair lock (not `main.sync`): the Spotlight queue never blocks on the busy main
    /// thread, and the lock's owner inherits the priority of whoever waits for it.
    private let generation = OSAllocatedUnfairLock(initialState: 0)

    /// Matches read from the index. Spotlight's cap is not "the first N of all matches": with 80,
    /// "coco" got 10 of its 212 files. 20 000 is every match of a real name; a two-letter word
    /// like "co" (~10 000 files outside ~/Library) takes ~0.3 s, "coco" ~30 ms.
    static let maxSpotlightResults = 20_000
    static let maxExactResults = 200
    /// Files listed after ranking (the list draws only the rows on screen).
    static let maxListed = 200

    struct Found {
        let items: [Item]
        /// Every file that matched, listed or not.
        let total: Int
    }

    func cancel() { generation.withLock { $0 += 1 } }

    func search(_ text: String, limit: Int = FileSearcher.maxListed, completion: @escaping (Found) -> Void) {
        let gen = generation.withLock { $0 += 1; return $0 }
        let tokens = text.split(separator: " ").map { Self.escape(String($0)) }.filter { !$0.isEmpty }
        guard !tokens.isEmpty else { completion(Found(items: [], total: 0)); return }
        let scopeAll = Preferences.fileSearchScopeAll
        let excluded = Preferences.excludedFolders.map { ($0 as NSString).expandingTildeInPath }

        queue.async { [weak self] in
            guard let self else { return }
            // Bail out early if the user kept typing.
            guard self.isCurrent(gen) else { return }

            let found = autoreleasepool {
                self.run(tokens: tokens, query: Query(text), limit: limit, gen: gen, scopeAll: scopeAll, excluded: excluded)
            }
            guard self.isCurrent(gen) else { return }
            DispatchQueue.main.async {
                if self.isCurrent(gen) { completion(found) }
            }
        }
    }

    private func isCurrent(_ gen: Int) -> Bool { generation.withLock { $0 == gen } }

    private static func escape(_ token: String) -> String {
        var t = token
        for ch in ["\\", "\"", "*", "?"] { t = t.replacingOccurrences(of: ch, with: ch == "\\" ? "\\\\" : "\\" + ch) }
        return t
    }

    private static func isNoise(_ path: String, excluded: [String]) -> Bool {
        if path.contains("/Library/") || path.contains("/.") || path.contains("/node_modules/") || path.hasSuffix(".app") {
            return true
        }
        for folder in excluded where !folder.isEmpty {
            if path == folder || path.hasPrefix(folder.hasSuffix("/") ? folder : folder + "/") {
                return true
            }
        }
        return false
    }

    /// Recently used files get a small boost.
    private static func recencyBoost(_ lastUsed: Date?, now: TimeInterval) -> Float {
        guard let lastUsed else { return 0 }
        let days = (now - lastUsed.timeIntervalSince1970) / 86400
        return days < 2 ? 0.8 : days < 14 ? 0.5 : days < 90 ? 0.2 : 0
    }

    private static let computerScope: CFArray = [kMDQueryScopeComputer as String] as CFArray

    /// The visible folders of the home folder, minus ~/Library: searching ~ itself spends most
    /// of the matches on caches and app data that `isNoise` throws away anyway (for "co", 44 000
    /// of 54 000). Also returns the home folder's own visible entries, which a scope never lists.
    private static func homeScope() -> (folders: [String], entries: [(path: String, isDir: Bool)]) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: home, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])) ?? []
        var folders: [String] = []
        var entries: [(String, Bool)] = []
        for url in urls where url.lastPathComponent != "Library" {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            let isDir = values?.isDirectory == true && values?.isPackage != true
            if isDir { folders.append(url.path) }
            if url.pathExtension != "app" { entries.append((url.path, isDir)) }
        }
        return (folders, entries)
    }

    private func run(tokens: [String], query q: Query, limit: Int, gen: Int, scopeAll: Bool, excluded: [String]) -> Found {
        let filters = " && kMDItemContentType != \"com.apple.application-bundle\""
            + " && kMDItemSupportFileType != \"MDSystemFile\""
        // Files named exactly what was typed (any extension) are asked for on their own first, so
        // they are there even when a short word reaches the cap of the prefix query.
        let exact = tokens.joined(separator: " ")
        let exactQuery = "(kMDItemFSName == \"\(exact)\"cd || kMDItemFSName == \"\(exact).*\"cd)" + filters
        let prefixQuery = "(" + tokens.map { "kMDItemFSName == \"\($0)*\"cdw" }.joined(separator: " && ") + ")" + filters
        let home = scopeAll ? nil : Self.homeScope()
        let scope = home.map { $0.folders as CFArray } ?? Self.computerScope

        // First pass, on every match: the name's fuzzy score and the path depth (both free).
        // The last-used date and the type cost ~0.2 ms per file, so only the best get them.
        var candidates = TopK<(path: String, item: MDItem?, isDir: Bool)>(limit + 100)
        var seen = Set<String>()
        func consider(_ path: String, item: MDItem?, isDir: Bool) {
            guard !Self.isNoise(path, excluded: excluded), seen.insert(path).inserted else { return }
            let name = (path as NSString).lastPathComponent
            var s = matcher.score(q, SearchKey(name))
            if s == -.infinity { s = -1 }
            // "coco" scores Coco.md barely above cocoyaxi/: the fuzzy score ignores extensions.
            if Fuzzy.fold((name as NSString).deletingPathExtension).lowercased() == q.normalized { s += Fuzzy.exactBonus }
            s -= Float(path.count) * 0.002   // shallower paths first
            candidates.add(s, (path, item, isDir))
        }

        if let home {
            let words = q.normalized.split(separator: " ").map(String.init)
            for entry in home.entries {
                let nameWords = MatchTier.words(Fuzzy.fold((entry.path as NSString).lastPathComponent))
                if words.allSatisfy({ w in nameWords.contains { $0.hasPrefix(w) } }) { consider(entry.path, item: nil, isDir: entry.isDir) }
            }
        }

        var queries: [MDQuery] = []   // keep the MDItems of the candidates alive
        defer { queries.forEach { MDQueryStop($0) } }
        for (qs, maxCount) in [(exactQuery, Self.maxExactResults), (prefixQuery, Self.maxSpotlightResults)] {
            guard let mdq = MDQueryCreate(kCFAllocatorDefault, qs as CFString, nil, nil) else { continue }
            queries.append(mdq)
            MDQuerySetMaxCount(mdq, maxCount)
            MDQuerySetSearchScope(mdq, scope, 0)
            MDQueryExecute(mdq, CFOptionFlags(kMDQuerySynchronous.rawValue))
            guard isCurrent(gen) else { return Found(items: [], total: 0) }

            for i in 0..<MDQueryGetResultCount(mdq) {
                if i & 255 == 0, !isCurrent(gen) { return Found(items: [], total: 0) }
                guard let raw = MDQueryGetResultAtIndex(mdq, i) else { continue }
                let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
                guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String else { continue }
                consider(path, item: item, isDir: false)
            }
        }

        // Second pass, on the candidates only: recently used files go up.
        let now = Date().timeIntervalSince1970
        var top = TopK<(path: String, isDir: Bool)>(limit)
        for c in candidates.items {
            guard isCurrent(gen) else { return Found(items: [], total: 0) }
            var s = c.score
            var isDir = c.value.isDir
            if let item = c.value.item, let attrs = MDItemCopyAttributes(item, Self.detailAttrs) as? [CFString: Any] {
                s += Self.recencyBoost(attrs[kMDItemLastUsedDate] as? Date, now: now)
                isDir = attrs[kMDItemContentType] as? String == "public.folder"
            }
            top.add(s, (c.value.path, isDir))
        }
        let items = top.items.map { Self.makeItem(path: $0.value.path, isDir: $0.value.isDir) }
        return Found(items: items, total: seen.count)
    }

    private static let detailAttrs: CFArray = [kMDItemLastUsedDate, kMDItemContentType] as CFArray

    static func makeItem(path: String, isDir: Bool) -> Item {
        let parent = (path as NSString).deletingLastPathComponent
        return Item(id: path, title: (path as NSString).lastPathComponent, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                    kind: isDir ? .folder : .file, icon: isDir ? .file(path) : .thumbnail(path),
                    action: .open(URL(fileURLWithPath: path)), path: path)
    }
}
