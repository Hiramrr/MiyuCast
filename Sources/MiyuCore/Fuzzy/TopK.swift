/// Keeps the best K results without sorting everything (binary insertion).
/// Ties keep insertion order. Inlinable so it is specialized in the modules that use it.
@frozen
public struct TopK<T> {
    public let k: Int
    @usableFromInline var storage: [(score: Float, value: T)] = []

    /// Best first.
    @inlinable public var items: [(score: Float, value: T)] { storage }

    @inlinable
    public init(_ k: Int) {
        self.k = k
        storage.reserveCapacity(k + 1)
    }

    @inlinable
    public mutating func add(_ score: Float, _ value: T) {
        guard k > 0 else { return }
        if storage.count == k, let last = storage.last, score <= last.score { return }
        var lo = 0, hi = storage.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            if storage[mid].score >= score { lo = mid + 1 } else { hi = mid }
        }
        storage.insert((score, value), at: lo)
        if storage.count > k { storage.removeLast() }
    }
}
