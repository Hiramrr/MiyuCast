/// Many search keys stored as a structure of arrays: every key's bytes and bonus codes live
/// in two shared buffers, and the masks in one dense array. Rejecting a key reads 8 bytes,
/// and there is no per-key allocation (about 3× less memory than an array of `SearchKey`).
///
/// Each key belongs to a group (an item with aliases). Keys of the same group must be
/// appended one after another; a group scores as its best key minus that key's penalty.
public struct KeyIndex {
    private var bytes = ContiguousArray<UInt8>()
    private var codes = ContiguousArray<UInt8>()
    private var offsets: ContiguousArray<UInt32> = [0]
    private var masks = ContiguousArray<UInt64>()
    private var groups = ContiguousArray<Int32>()
    private var penalties = ContiguousArray<Float>()

    public init() {}

    public init(reservingKeys keys: Int, bytes: Int) {
        self.bytes.reserveCapacity(bytes)
        codes.reserveCapacity(bytes)
        offsets.reserveCapacity(keys + 1)
        masks.reserveCapacity(keys)
        groups.reserveCapacity(keys)
        penalties.reserveCapacity(keys)
    }

    public var count: Int { masks.count }

    /// Adds a key. Returns its position.
    @discardableResult
    public mutating func append(_ text: String, group: Int, penalty: Float = 0) -> Int {
        let mask = Fuzzy.encode(text, bytes: &bytes, codes: &codes)
        offsets.append(UInt32(bytes.count))
        masks.append(mask)
        groups.append(Int32(group))
        penalties.append(penalty)
        return masks.count - 1
    }

    @inline(__always)
    private func withKey<R>(_ i: Int, _ body: (UnsafeBufferPointer<UInt8>, UnsafeBufferPointer<UInt8>, UInt64) -> R) -> R {
        let lo = Int(offsets[i]), hi = Int(offsets[i + 1])
        return bytes.withUnsafeBufferPointer { b in
            codes.withUnsafeBufferPointer { c in
                body(UnsafeBufferPointer(rebasing: b[lo..<hi]), UnsafeBufferPointer(rebasing: c[lo..<hi]), masks[i])
            }
        }
    }

    /// Calls `body(group, score)` once per group with at least one matching key, in order.
    public func forEachMatch(_ q: Query, using matcher: FuzzyMatcher, _ body: (_ group: Int, _ score: Float) -> Void) {
        let need = q.mask
        bytes.withUnsafeBufferPointer { B in
            codes.withUnsafeBufferPointer { C in
                var group: Int32 = -1
                var best = -Float.infinity
                for i in 0..<masks.count {
                    // One AND rejects almost every key without touching its bytes.
                    let mask = masks[i]
                    if need & mask != need { continue }
                    let lo = Int(offsets[i]), hi = Int(offsets[i + 1])
                    let s = matcher.score(q, hay: UnsafeBufferPointer(rebasing: B[lo..<hi]),
                                          codes: UnsafeBufferPointer(rebasing: C[lo..<hi]), mask: mask)
                    if s == -.infinity { continue }
                    let g = groups[i]
                    if g != group {
                        if best > -.infinity { body(Int(group), best) }
                        group = g
                        best = -.infinity
                    }
                    let adjusted = s - penalties[i]
                    if adjusted > best { best = adjusted }
                }
                if best > -.infinity { body(Int(group), best) }
            }
        }
    }

    /// The best `limit` groups (best first) and how many groups matched in total.
    public func search(_ q: Query, limit: Int, using matcher: FuzzyMatcher) -> (top: [(score: Float, group: Int)], hits: Int) {
        var top = TopK<Int>(limit)
        var hits = 0
        forEachMatch(q, using: matcher) { g, s in
            hits += 1
            top.add(s, g)
        }
        return (top.items.map { ($0.score, $0.value) }, hits)
    }

    /// Score of the query against one key (no penalty), or -inf.
    public func score(_ q: Query, key: Int, using matcher: FuzzyMatcher) -> Float {
        withKey(key) { matcher.score(q, hay: $0, codes: $1, mask: $2) }
    }

    /// Byte positions of the key matched by the query (for highlighting).
    public func positions(_ q: Query, key: Int, using matcher: FuzzyMatcher) -> [Int] {
        withKey(key) { matcher.positions(q, hay: $0, codes: $1, mask: $2) }
    }
}
