import Foundation

/// Ranks a `SearchIndex` for a query, blending fuzzy score, item kind and what the user
/// opened before. Not thread safe (owns a `FuzzyMatcher`); the app uses it on the main thread.
public final class Ranker {
    private let matcher = FuzzyMatcher()

    public init() {}

    public func rank(_ q: Query, in index: SearchIndex, frecency: Frecency, limit: Int = 30) -> [Item] {
        let picks = frecency.picks(for: q.normalized)
        var top = TopK<Int>(limit)
        index.keys.forEachMatch(q, using: matcher) { g, score in
            let item = index.items[g]
            let learned = picks?[item.id].map(Frecency.learnedBoost(picks:)) ?? 0
            top.add(score + (item.kind.weight + frecency.boost(item.id) + learned), g)
        }
        return top.items.map { index.items[$0.value] }
    }

    public func recents(_ n: Int, in index: SearchIndex, frecency: Frecency) -> [Item] {
        Array(frecency.top(n * 2).compactMap { index.item(id: $0) }.prefix(n))
    }

    /// Positions (indices into `title` Characters) to highlight.
    public func highlight(_ q: Query, _ item: Item, in index: SearchIndex) -> Set<Int> {
        guard !q.isEmpty else { return [] }
        let bytes = index.titleKey(of: item).map { index.keys.positions(q, key: $0, using: matcher) }
            ?? matcher.positions(q, SearchKey(item.title))
        return Self.characterIndices(ofBytes: bytes, in: item.title)
    }

    /// Maps byte offsets of the folded title back to Character indices of the original.
    static func characterIndices(ofBytes bytes: [Int], in title: String) -> Set<Int> {
        guard !bytes.isEmpty else { return [] }
        // Fast path for ASCII titles: UTF-8 byte offsets are identical to Character indices.
        if title.utf8.allSatisfy({ $0 < 0x80 }) { return Set(bytes) }
        var marked = [Bool](repeating: false, count: Fuzzy.maxLen)
        for b in bytes where b < Fuzzy.maxLen { marked[b] = true }
        var out = Set<Int>()
        var off = 0
        for (ci, ch) in title.enumerated() {
            let len = Fuzzy.fold(String(ch)).utf8.count
            for b in off..<min(off + len, Fuzzy.maxLen) where marked[b] { out.insert(ci); break }
            off += len
            if off >= Fuzzy.maxLen { break }
        }
        return out
    }
}
