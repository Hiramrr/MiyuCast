import Foundation

/// Which bytes matched, for highlighting the rows on screen. Runs the full DP with traceback, so
/// it is much slower than `score` and only used for the handful of visible results.
extension FuzzyMatcher {
    /// Byte positions matched by the tokens (for highlighting; a byte can appear twice when
    /// tokens overlap), or empty if the query does not match.
    public func positions(_ q: Query, _ key: SearchKey) -> [Int] {
        key.bytes.withUnsafeBufferPointer { h in
            key.codes.withUnsafeBufferPointer { c in positions(q, hay: h, codes: c, mask: key.mask) }
        }
    }

    func positions(_ q: Query, hay: UnsafeBufferPointer<UInt8>, codes: UnsafeBufferPointer<UInt8>, mask: UInt64) -> [Int] {
        guard !q.isEmpty, q.mask & mask == q.mask else { return [] }
        if q.tokens.count == 1 {
            return q.tokens[0].withUnsafeBufferPointer { positions(token: $0, hay: hay, codes: codes) }
        }
        var out: [Int] = []
        for t in q.tokens {
            let p = t.withUnsafeBufferPointer { positions(token: $0, hay: hay, codes: codes) }
            if p.isEmpty { return [] }
            out += p
        }
        return out
    }

    /// Byte positions of the best alignment of one token (only used for the rows on screen).
    private func positions(token needle: UnsafeBufferPointer<UInt8>, hay: UnsafeBufferPointer<UInt8>,
                           codes: UnsafeBufferPointer<UInt8>) -> [Int] {
        let n = needle.count, m = hay.count
        guard n > 0, n <= m, n <= Fuzzy.maxNeedle, m <= Fuzzy.maxLen, codes.count >= m else { return [] }

        let first = self.firstPos
        var k = 0
        var target = needle[0]
        for j in 0..<m where hay[j] == target {
            first[k] = j
            k += 1
            if k == n { break }
            target = needle[k]
        }
        if k < n { return [] }

        let bonus = self.bonus

        // Single-character fast path (matches DP backtracking: picks the latest position with max bonus).
        if n == 1 {
            let nc = needle[0]
            var bestScore: Float = -.infinity
            var bestJ = first[0]
            for j in first[0]..<m where hay[j] == nc {
                let b = bonus[Int(codes[j])]
                if b >= bestScore { bestScore = b; bestJ = j }
            }
            return [bestJ]
        }

        if n == m { return Array(0..<n) }

        let lastByte = needle[n - 1]
        var lastEnd = m - 1
        while hay[lastEnd] != lastByte { lastEnd -= 1 }

        let D: UnsafeMutablePointer<Float>
        let M: UnsafeMutablePointer<Float>
        if let pd = posD, let pm = posM {
            D = pd; M = pm
        } else {
            let cap = Fuzzy.maxNeedle * Fuzzy.maxLen
            D = .allocate(capacity: cap)
            M = .allocate(capacity: cap)
            posD = D; posM = M
        }

        let minF = -Float.infinity
        // Row 0
        do {
            let nc = needle[0]
            let jStart = first[0]
            let jEnd = lastEnd - (n - 1)
            var prev = minF
            let gap = Fuzzy.gapInner
            for j in jStart...jEnd {
                if hay[j] == nc {
                    let s = Float(j) * Fuzzy.gapLeading + bonus[Int(codes[j])]
                    D[j] = s
                    prev = max(s, prev + gap)
                } else {
                    D[j] = minF
                    prev = prev + gap
                }
                M[j] = prev
            }
        }
        // Rows 1 ..< n
        for i in 1..<n {
            let row = i * m
            let prevRow = row - m
            var prev = minF
            let gap = (i == n - 1) ? Fuzzy.gapTrailing : Fuzzy.gapInner
            let nc = needle[i]
            let jStart = first[i]
            let jEnd = lastEnd - (n - 1 - i)
            for j in jStart...jEnd {
                if hay[j] == nc {
                    let b = bonus[Int(codes[j])]
                    let s = max(M[prevRow + j - 1] + b, D[prevRow + j - 1] + Fuzzy.consecutive)
                    D[row + j] = s
                    prev = max(s, prev + gap)
                } else {
                    D[row + j] = minF
                    prev = prev + gap
                }
                M[row + j] = prev
            }
        }

        var pos = [Int](repeating: 0, count: n)
        var matchRequired = false
        var j = lastEnd
        var i = n - 1
        while i >= 0 {
            let row = i * m
            let jMin = first[i]
            while j >= jMin {
                let d = D[row + j]
                if d != minF && (matchRequired || d == M[row + j]) {
                    matchRequired = i > 0 && j > 0 && d == D[row - m + j - 1] + Fuzzy.consecutive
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
