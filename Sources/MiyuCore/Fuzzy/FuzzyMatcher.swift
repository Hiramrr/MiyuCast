/// Scores queries against keys. Not thread safe: owns scratch buffers. Use one per thread.
/// The highlighting traceback (`positions`) is in FuzzyMatcher+Positions.swift.
public final class FuzzyMatcher {
    let scratch: UnsafeMutablePointer<Float>
    /// Copy of `Fuzzy.bonusValues`, so the hot loop reads a plain pointer.
    let bonus: UnsafeMutablePointer<Float>
    /// Earliest and latest valid match positions of each needle byte in the current candidate.
    let firstPos: UnsafeMutablePointer<Int>
    let lastPos: UnsafeMutablePointer<Int>
    /// Reusable full DP matrices for `positions(...)` (allocated lazily on first highlight call).
    var posD: UnsafeMutablePointer<Float>?
    var posM: UnsafeMutablePointer<Float>?

    public init() {
        scratch = .allocate(capacity: 4 * Fuzzy.maxLen)
        bonus = .allocate(capacity: Fuzzy.bonusValues.count)
        bonus.initialize(from: Fuzzy.bonusValues, count: Fuzzy.bonusValues.count)
        firstPos = .allocate(capacity: Fuzzy.maxNeedle)
        lastPos = .allocate(capacity: Fuzzy.maxNeedle)
    }

    deinit {
        scratch.deallocate()
        bonus.deallocate()
        firstPos.deallocate()
        lastPos.deallocate()
        posD?.deallocate()
        posM?.deallocate()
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
        return scoreUncheckedMask(q, hay: hay, codes: codes)
    }

    /// Fast subsequence check without scoring (used to reject multi-token non-matches before DP).
    @inline(__always)
    func isSubsequence(_ needle: UnsafeBufferPointer<UInt8>, in hay: UnsafeBufferPointer<UInt8>) -> Bool {
        let n = needle.count, m = hay.count
        if n == 0 { return true }
        if n > m { return false }
        var k = 0
        var target = needle[0]
        for j in 0..<m where hay[j] == target {
            k += 1
            if k == n { return true }
            target = needle[k]
        }
        return false
    }

    /// Scores `q` when the caller has already verified `q.mask & mask == q.mask`.
    @inline(__always)
    func scoreUncheckedMask(_ q: Query, hay: UnsafeBufferPointer<UInt8>, codes: UnsafeBufferPointer<UInt8>) -> Float {
        let count = q.tokens.count
        if count == 0 { return 0 }
        if count == 1 {
            return q.tokens[0].withUnsafeBufferPointer { scoreToken($0, hay, codes) }
        }
        for t in 1..<count {
            let ok = q.tokens[t].withUnsafeBufferPointer { isSubsequence($0, in: hay) }
            if !ok { return -.infinity }
        }
        var total: Float = 0
        for t in q.tokens {
            let s = t.withUnsafeBufferPointer { scoreToken($0, hay, codes) }
            if s == -.infinity { return -.infinity }
            total += s
        }
        return total
    }

    func scoreToken(_ needle: UnsafeBufferPointer<UInt8>,
                    _ hay: UnsafeBufferPointer<UInt8>,
                    _ codes: UnsafeBufferPointer<UInt8>) -> Float {
        let n = needle.count, m = hay.count
        if n == 0 { return 0 }
        if n > m || n > Fuzzy.maxNeedle || m > Fuzzy.maxLen || codes.count < m { return -.infinity }

        let bonus = self.bonus

        // Single-character fast path: register-only scan (no DP array writes), bit-for-bit identical to DP.
        if n == 1 {
            let nc = needle[0]
            var prev: Float = -.infinity
            for j in 0..<m {
                if hay[j] == nc {
                    let s = Float(j) * Fuzzy.gapLeading + bonus[Int(codes[j])]
                    prev = max(s, prev + Fuzzy.gapTrailing)
                } else {
                    prev += Fuzzy.gapTrailing
                }
            }
            if prev == -.infinity { return -.infinity }
            var extra: Float = 0
            if hay[0] == nc {
                extra = Fuzzy.prefixBonus
                if m == 1 { extra += Fuzzy.exactBonus }
            }
            return prev + extra
        }

        // Fast subsequence rejection while recording the earliest valid match index for each needle byte.
        let first = self.firstPos
        var k = 0
        var target = needle[0]
        for j in 0..<m where hay[j] == target {
            first[k] = j
            k += 1
            if k == n { break }
            target = needle[k]
        }
        if k < n { return -.infinity }

        // Exact-length match fast path: every byte matches in place (all bonuses < consecutive = 1.0).
        if n == m {
            var score = bonus[Int(codes[0])]
            for _ in 1..<n { score += Fuzzy.consecutive }
            return score + Fuzzy.prefixBonus + Fuzzy.exactBonus
        }

        let isPrefix = first[n - 1] == n - 1
        // Prefix fast path: when hay[0..<n] == needle and codes[0] == 1 (max bonus 0.9),
        // alignment 0..<n achieves max starting bonus, max step gain (+1.0), and minimum gap penalty,
        // so it is mathematically guaranteed to be the global optimum without backward scan or DP.
        if isPrefix && codes[0] == 1 {
            var score = bonus[1]
            for _ in 1..<n { score += Fuzzy.consecutive }
            var rem = m - n
            while rem > 0 {
                score += Fuzzy.gapTrailing
                rem -= 1
            }
            return score + Fuzzy.prefixBonus
        }

        let extra: Float = isPrefix ? Fuzzy.prefixBonus : 0

        // Backward subsequence scan: finds the tightest latest valid match position `last[i]` for every needle byte.
        let last = self.lastPos
        var bk = n - 1
        var bTarget = needle[bk]
        var jBack = m - 1
        var unique = true
        while jBack >= 0 {
            if hay[jBack] == bTarget {
                last[bk] = jBack
                if jBack != first[bk] { unique = false }
                if bk == 0 { break }
                bk -= 1
                bTarget = needle[bk]
            }
            jBack -= 1
        }
        let lastEnd = last[n - 1]

        // Unique-alignment fast path: when first[i] == last[i] for every i, only ONE alignment exists
        // in the entire string — compute its exact score in O(n) with zero DP matrix work.
        if unique {
            let j0 = first[0]
            var score = Float(j0) * Fuzzy.gapLeading + bonus[Int(codes[j0])]
            var prevJ = j0
            for i in 1..<n {
                let curJ = first[i]
                if curJ == prevJ + 1 {
                    score += Fuzzy.consecutive
                } else {
                    var gap = curJ - prevJ - 1
                    while gap > 0 {
                        score += Fuzzy.gapInner
                        gap -= 1
                    }
                    score += bonus[Int(codes[curJ])]
                }
                prevJ = curJ
            }
            var rem = m - 1 - lastEnd
            while rem > 0 {
                score += Fuzzy.gapTrailing
                rem -= 1
            }
            return score + extra
        }

        let L = Fuzzy.maxLen
        var pD = scratch, pM = scratch + L, cD = scratch + 2 * L, cM = scratch + 3 * L
        let minF = -Float.infinity

        // Row 0 (peeled): j runs strictly within first[0] ... last[1] - 1.
        do {
            let nc = needle[0]
            let jStart = first[0]
            let jEnd = last[1] - 1
            var prev = minF
            let gap = Fuzzy.gapInner
            for j in jStart...jEnd {
                if hay[j] == nc {
                    let s = Float(j) * Fuzzy.gapLeading + bonus[Int(codes[j])]
                    pD[j] = s
                    prev = max(s, prev + gap)
                } else {
                    pD[j] = minF
                    prev = prev + gap
                }
                pM[j] = prev
            }
        }

        // Rows 1 ..< n: each row runs strictly within first[i] ... (last[i+1]-1 or lastEnd).
        for i in 1..<n {
            var prev = minF
            let isLast = i == n - 1
            let gap = isLast ? Fuzzy.gapTrailing : Fuzzy.gapInner
            let nc = needle[i]
            let jStart = first[i]
            let jEnd = isLast ? lastEnd : (last[i + 1] - 1)
            for j in jStart...jEnd {
                if hay[j] == nc {
                    let b = bonus[Int(codes[j])]
                    let s = max(pM[j - 1] + b, pD[j - 1] + Fuzzy.consecutive)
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

        // Trailing unmatched bytes past `lastEnd` only add `gapTrailing` each (same rounding as full DP).
        var res = pM[lastEnd]
        var rem = m - 1 - lastEnd
        while rem > 0 {
            res += Fuzzy.gapTrailing
            rem -= 1
        }
        return res + extra
    }
}
