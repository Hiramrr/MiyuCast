/// Scores queries against keys. Not thread safe: owns scratch buffers. Use one per thread.
public final class FuzzyMatcher {
    private let scratch: UnsafeMutablePointer<Float>
    /// Copy of `Fuzzy.bonusValues`, so the hot loop reads a plain pointer.
    private let bonus: UnsafeMutablePointer<Float>

    public init() {
        scratch = .allocate(capacity: 4 * Fuzzy.maxLen)
        bonus = .allocate(capacity: Fuzzy.bonusValues.count)
        bonus.initialize(from: Fuzzy.bonusValues, count: Fuzzy.bonusValues.count)
    }

    deinit {
        scratch.deallocate()
        bonus.deallocate()
    }

    /// Score of the whole query against a key, or -inf when it does not match.
    public func score(_ q: Query, _ key: SearchKey) -> Float {
        key.bytes.withUnsafeBufferPointer { h in
            key.codes.withUnsafeBufferPointer { c in score(q, hay: h, codes: c, mask: key.mask) }
        }
    }

    @inline(__always)
    func score(_ q: Query, hay: UnsafeBufferPointer<UInt8>, codes: UnsafeBufferPointer<UInt8>, mask: UInt64) -> Float {
        if q.mask & mask != q.mask { return -.infinity }
        var total: Float = 0
        for t in q.tokens {
            let s = t.withUnsafeBufferPointer { scoreToken($0, hay, codes) }
            if s == -.infinity { return -.infinity }
            total += s
        }
        return total
    }

    private func scoreToken(_ needle: UnsafeBufferPointer<UInt8>,
                            _ hay: UnsafeBufferPointer<UInt8>,
                            _ codes: UnsafeBufferPointer<UInt8>) -> Float {
        let n = needle.count, m = hay.count
        if n == 0 { return 0 }
        if n > m { return -.infinity }

        // Fast subsequence rejection.
        var k = 0
        for j in 0..<m where hay[j] == needle[k] {
            k += 1
            if k == n { break }
        }
        if k < n { return -.infinity }

        var extra: Float = 0
        var isPrefix = true
        for i in 0..<n where hay[i] != needle[i] { isPrefix = false; break }
        if isPrefix { extra += Fuzzy.prefixBonus; if n == m { extra += Fuzzy.exactBonus } }

        let L = Fuzzy.maxLen
        let bonus = self.bonus
        var pD = scratch, pM = scratch + L, cD = scratch + 2 * L, cM = scratch + 3 * L
        let minF = -Float.infinity
        for i in 0..<n {
            var prev = minF
            let gap = (i == n - 1) ? Fuzzy.gapTrailing : Fuzzy.gapInner
            let nc = needle[i]
            for j in 0..<m {
                if hay[j] == nc {
                    let b = bonus[Int(codes[j])]
                    var s = minF
                    if i == 0 {
                        s = Float(j) * Fuzzy.gapLeading + b
                    } else if j > 0 {
                        s = max(pM[j - 1] + b, pD[j - 1] + Fuzzy.consecutive)
                    }
                    cD[j] = s
                    prev = max(s, prev + gap)
                } else {
                    cD[j] = minF
                    prev = prev + gap
                }
                cM[j] = prev
            }
            swap(&pD, &cD)
            swap(&pM, &cM)
        }
        return pM[m - 1] + extra
    }

    /// Byte positions matched by the tokens (for highlighting; a byte can appear twice when
    /// tokens overlap), or empty if the query does not match.
    public func positions(_ q: Query, _ key: SearchKey) -> [Int] {
        key.bytes.withUnsafeBufferPointer { h in
            key.codes.withUnsafeBufferPointer { c in positions(q, hay: h, codes: c, mask: key.mask) }
        }
    }

    func positions(_ q: Query, hay: UnsafeBufferPointer<UInt8>, codes: UnsafeBufferPointer<UInt8>, mask: UInt64) -> [Int] {
        guard !q.isEmpty, score(q, hay: hay, codes: codes, mask: mask) > -.infinity else { return [] }
        if q.tokens.count == 1 { return q.tokens[0].withUnsafeBufferPointer { positions(token: $0, hay: hay, codes: codes) } }
        var out: [Int] = []
        for t in q.tokens {
            out += t.withUnsafeBufferPointer { positions(token: $0, hay: hay, codes: codes) }
        }
        return out
    }

    /// Byte positions of the best alignment of one token (only used for the rows on screen).
    private func positions(token needle: UnsafeBufferPointer<UInt8>, hay: UnsafeBufferPointer<UInt8>,
                           codes: UnsafeBufferPointer<UInt8>) -> [Int] {
        let n = needle.count, m = hay.count
        guard n > 0, n <= m, scoreToken(needle, hay, codes) > -.infinity else { return [] }
        let minF = -Float.infinity
        var D = [Float](repeating: minF, count: n * m)
        var M = [Float](repeating: minF, count: n * m)
        for i in 0..<n {
            var prev = minF
            let gap = (i == n - 1) ? Fuzzy.gapTrailing : Fuzzy.gapInner
            for j in 0..<m {
                if hay[j] == needle[i] {
                    let b = bonus[Int(codes[j])]
                    var s = minF
                    if i == 0 { s = Float(j) * Fuzzy.gapLeading + b }
                    else if j > 0 {
                        s = max(M[(i - 1) * m + j - 1] + b, D[(i - 1) * m + j - 1] + Fuzzy.consecutive)
                    }
                    D[i * m + j] = s
                    prev = max(s, prev + gap)
                } else {
                    prev = prev + gap
                }
                M[i * m + j] = prev
            }
        }
        var pos = [Int](repeating: 0, count: n)
        var matchRequired = false
        var j = m - 1
        var i = n - 1
        while i >= 0 {
            while j >= 0 {
                let d = D[i * m + j]
                if d != minF && (matchRequired || d == M[i * m + j]) {
                    matchRequired = i > 0 && j > 0 && M[i * m + j] == D[(i - 1) * m + j - 1] + Fuzzy.consecutive
                    pos[i] = j
                    j -= 1
                    break
                }
                j -= 1
            }
            i -= 1
        }
        return pos
    }
}
