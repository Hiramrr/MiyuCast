import Foundation

// Fuzzy matching based on the fzy algorithm (John Hawthorn): a Smith-Waterman style
// dynamic program with affine gap penalties and bonuses for matches at word starts,
// after separators and on camelCase humps. It is the same family fzf v2 / nucleo use and
// produces the "it found what I meant" ranking (vsc → Visual Studio Code).
//
// Speed tricks:
//  1. Every candidate stores a 64-bit "character bag" mask. A candidate missing any query
//     letter is rejected with one AND instruction, before touching its bytes.
//  2. A linear subsequence scan rejects the rest of the non-matches.
//  3. Only real matches pay for the O(n·m) DP, which runs on two reusable rows of floats
//     (no allocation per keystroke). Bonuses are precomputed once per candidate.
//  4. Positions for highlighting are computed only for the ~8 rows on screen.

enum Fuzzy {
    static let maxLen = 128
    static let maxNeedle = 32

    static let gapLeading: Float = -0.005
    static let gapTrailing: Float = -0.005
    static let gapInner: Float = -0.01
    static let consecutive: Float = 1.0
    static let prefixBonus: Float = 1.0
    static let exactBonus: Float = 3.0

    @inline(__always) static func lower(_ c: UInt8) -> UInt8 { (c >= 65 && c <= 90) ? c &+ 32 : c }

    @inline(__always) static func isWordChar(_ c: UInt8) -> Bool {
        (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c >= 0x80
    }

    @inline(__always) static func bit(_ c: UInt8) -> UInt64 {
        switch c {
        case 97...122: return 1 << UInt64(c &- 97)
        case 48...57: return 1 << UInt64(c &- 48 &+ 26)
        default: return 1 << UInt64(36 + Int(c) % 28)
        }
    }

    static func bonus(last: UInt8, ch: UInt8) -> Float {
        guard isWordChar(ch) else { return 0 }
        if last == 0x2F || last == 0x5C { return 0.9 }   // after / or \
        if last == 0x2E { return 0.6 }                   // after .
        if !isWordChar(last) { return 0.8 }              // after space - _ ( etc.
        if ch >= 65 && ch <= 90 && last >= 97 && last <= 122 { return 0.7 } // camelCase
        if ch >= 48 && ch <= 57 && !(last >= 48 && last <= 57) { return 0.4 } // "Office2024"
        return 0
    }

    /// Accent/width folding so "musica" finds "Música".
    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}

/// Precomputed, immutable search representation of one string.
struct SearchKey {
    let bytes: ContiguousArray<UInt8>   // folded + lowercased UTF-8
    let bonus: ContiguousArray<Float>   // per-position bonus
    let mask: UInt64

    init(_ s: String) {
        var orig = ContiguousArray(Fuzzy.fold(s).utf8)
        if orig.count > Fuzzy.maxLen { orig.removeSubrange(Fuzzy.maxLen...) }
        var lower = orig
        var bonus = ContiguousArray<Float>(repeating: 0, count: orig.count)
        var last: UInt8 = 0x2F
        var mask: UInt64 = 0
        for i in 0..<orig.count {
            let c = orig[i]
            bonus[i] = Fuzzy.bonus(last: last, ch: c)
            let l = Fuzzy.lower(c)
            lower[i] = l
            mask |= Fuzzy.bit(l)
            last = c
        }
        self.bytes = lower
        self.bonus = bonus
        self.mask = mask
    }
}

/// A parsed query. Space separated tokens must all match (in any order), like fzf.
struct Query {
    let raw: String
    let normalized: String
    let tokens: [ContiguousArray<UInt8>]
    let masks: [UInt64]

    var isEmpty: Bool { tokens.isEmpty }

    init(_ s: String) {
        raw = s
        let folded = Fuzzy.fold(s).lowercased().trimmingCharacters(in: .whitespaces)
        normalized = folded
        var toks: [ContiguousArray<UInt8>] = []
        var masks: [UInt64] = []
        for part in folded.split(separator: " ", omittingEmptySubsequences: true).prefix(6) {
            var t = ContiguousArray(part.utf8)
            if t.count > Fuzzy.maxNeedle { t.removeSubrange(Fuzzy.maxNeedle...) }
            var m: UInt64 = 0
            for c in t { m |= Fuzzy.bit(c) }
            toks.append(t)
            masks.append(m)
        }
        tokens = toks
        self.masks = masks
    }
}

/// Not thread safe: owns scratch buffers. Use one per thread.
final class FuzzyMatcher {
    private let scratch: UnsafeMutablePointer<Float>

    init() { scratch = .allocate(capacity: 4 * Fuzzy.maxLen) }
    deinit { scratch.deallocate() }

    /// Score of the whole query against a key, or -inf when it does not match.
    @inline(__always)
    func score(_ q: Query, _ key: SearchKey) -> Float {
        let km = key.mask
        for m in q.masks where m & km != m { return -.infinity }
        var total: Float = 0
        for t in q.tokens {
            let s = score(t, key)
            if s == -.infinity { return -.infinity }
            total += s
        }
        return total
    }

    func score(_ needle: ContiguousArray<UInt8>, _ key: SearchKey) -> Float {
        needle.withUnsafeBufferPointer { n in
            key.bytes.withUnsafeBufferPointer { h in
                key.bonus.withUnsafeBufferPointer { b in score(n, h, b) }
            }
        }
    }

    private func score(_ needle: UnsafeBufferPointer<UInt8>,
                       _ hay: UnsafeBufferPointer<UInt8>,
                       _ bonus: UnsafeBufferPointer<Float>) -> Float {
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
        var pD = scratch, pM = scratch + L, cD = scratch + 2 * L, cM = scratch + 3 * L
        let minF = -Float.infinity
        for i in 0..<n {
            var prev = minF
            let gap = (i == n - 1) ? Fuzzy.gapTrailing : Fuzzy.gapInner
            let nc = needle[i]
            for j in 0..<m {
                if hay[j] == nc {
                    var s = minF
                    if i == 0 {
                        s = Float(j) * Fuzzy.gapLeading + bonus[j]
                    } else if j > 0 {
                        s = max(pM[j - 1] + bonus[j], pD[j - 1] + Fuzzy.consecutive)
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

    /// Byte positions of the best alignment (used only to highlight visible rows).
    func positions(_ needle: ContiguousArray<UInt8>, _ key: SearchKey) -> [Int] {
        let n = needle.count, m = key.bytes.count
        guard n > 0, n <= m, score(needle, key) > -.infinity else { return [] }
        let hay = key.bytes, bonus = key.bonus
        let minF = -Float.infinity
        var D = [Float](repeating: minF, count: n * m)
        var M = [Float](repeating: minF, count: n * m)
        for i in 0..<n {
            var prev = minF
            let gap = (i == n - 1) ? Fuzzy.gapTrailing : Fuzzy.gapInner
            for j in 0..<m {
                if hay[j] == needle[i] {
                    var s = minF
                    if i == 0 { s = Float(j) * Fuzzy.gapLeading + bonus[j] }
                    else if j > 0 {
                        s = max(M[(i - 1) * m + j - 1] + bonus[j], D[(i - 1) * m + j - 1] + Fuzzy.consecutive)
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

/// Keeps the best K results without sorting everything.
struct TopK<T> {
    let k: Int
    private(set) var items: [(score: Float, value: T)] = []

    init(_ k: Int) { self.k = k; items.reserveCapacity(k + 1) }

    @inline(__always)
    mutating func add(_ score: Float, _ value: T) {
        if items.count == k, let last = items.last, score <= last.score { return }
        var lo = 0, hi = items.count
        while lo < hi {
            let mid = (lo + hi) >> 1
            if items[mid].score >= score { lo = mid + 1 } else { hi = mid }
        }
        items.insert((score, value), at: lo)
        if items.count > k { items.removeLast() }
    }
}
