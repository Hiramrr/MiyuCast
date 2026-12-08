import CoreServices
import Foundation
import MiyuCore
import os

/// Searches files through the Spotlight index (already maintained by macOS, so MiyuCast
/// keeps no file index in RAM). Uses the low-level MDQuery API with a hard result cap,
/// word-prefix matching (served straight from the index) and re-ranks with the fuzzy scorer.
final class FileSearcher {
    private let queue = WorkQueues.spotlight
    private let matcher = FuzzyMatcher()   // only touched on `queue`
    /// Bumped on the main thread at every keystroke, read from `queue` to drop stale searches.
    /// An unfair lock (not `main.sync`): the Spotlight queue never blocks on the busy main
    /// thread, and the lock's owner inherits the priority of whoever waits for it.
    private let generation = OSAllocatedUnfairLock(initialState: 0)

    static let maxSpotlightResults = 80

    func cancel() { generation.withLock { $0 += 1 } }

    func search(_ text: String, limit: Int = 6, completion: @escaping ([Item]) -> Void) {
        let gen = generation.withLock { $0 += 1; return $0 }
        let tokens = text.split(separator: " ").map { Self.escape(String($0)) }.filter { !$0.isEmpty }
        guard !tokens.isEmpty else { completion([]); return }

        queue.async { [weak self] in
            guard let self else { return }
            // Bail out early if the user kept typing.
            guard self.isCurrent(gen) else { return }

            let items = self.run(tokens: tokens, query: Query(text), limit: limit)
            DispatchQueue.main.async {
                if self.isCurrent(gen) { completion(items) }
            }
        }
    }

    private func isCurrent(_ gen: Int) -> Bool { generation.withLock { $0 == gen } }

    private static func escape(_ token: String) -> String {
        var t = token
        for ch in ["\\", "\"", "*", "?"] { t = t.replacingOccurrences(of: ch, with: ch == "\\" ? "\\\\" : "\\" + ch) }
        return t
    }

    private static func isNoise(_ path: String) -> Bool {
        path.contains("/Library/") || path.contains("/.") || path.contains("/node_modules/") || path.hasSuffix(".app")
    }

    /// Recently used files get a small boost.
    private static func recencyBoost(_ lastUsed: Date?, now: TimeInterval) -> Float {
        guard let lastUsed else { return 0 }
        let days = (now - lastUsed.timeIntervalSince1970) / 86400
        return days < 2 ? 0.8 : days < 14 ? 0.5 : days < 90 ? 0.2 : 0
    }

    private func run(tokens: [String], query q: Query, limit: Int) -> [Item] {
        let clauses = tokens.map { "kMDItemFSName == \"\($0)*\"cdw" }
        let qs = "(" + clauses.joined(separator: " && ") + ")"
            + " && kMDItemContentType != \"com.apple.application-bundle\""
            + " && kMDItemSupportFileType != \"MDSystemFile\""
        guard let mdq = MDQueryCreate(kCFAllocatorDefault, qs as CFString, nil, nil) else { return [] }
        MDQuerySetMaxCount(mdq, Self.maxSpotlightResults)
        MDQuerySetSearchScope(mdq, [kMDQueryScopeHome as String] as CFArray, 0)
        MDQueryExecute(mdq, CFOptionFlags(kMDQuerySynchronous.rawValue))

        let now = Date().timeIntervalSince1970
        var top = TopK<(path: String, isDir: Bool)>(limit)
        for i in 0..<MDQueryGetResultCount(mdq) {
            guard let raw = MDQueryGetResultAtIndex(mdq, i) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !Self.isNoise(path) else { continue }
            let name = (path as NSString).lastPathComponent
            var s = matcher.score(q, SearchKey(name))
            if s == -.infinity { s = -1 }
            s += Self.recencyBoost(MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date, now: now)
            s -= Float(path.count) * 0.002   // shallower paths first
            let type = MDItemCopyAttribute(item, kMDItemContentType) as? String
            top.add(s, (path, type == "public.folder"))
        }
        return top.items.map { Self.makeItem(path: $0.value.path, isDir: $0.value.isDir) }
    }

    static func makeItem(path: String, isDir: Bool) -> Item {
        let parent = (path as NSString).deletingLastPathComponent
        return Item(id: path, title: (path as NSString).lastPathComponent, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                    kind: isDir ? .folder : .file, icon: isDir ? .file(path) : .thumbnail(path),
                    action: .open(URL(fileURLWithPath: path)), path: path)
    }
}
