/// A parsed query. Space separated tokens must all match (in any order), like fzf.
public struct Query {
    public let raw: String
    /// Folded, lowercased and trimmed text (the key for learned picks).
    public let normalized: String
    public let tokens: [ContiguousArray<UInt8>]
    public let masks: [UInt64]
    /// Union of all token masks: a key that lacks any of these letters cannot match.
    public let mask: UInt64

    public var isEmpty: Bool { tokens.isEmpty }

    public static let maxTokens = 6

    public init(_ s: String) {
        raw = s
        var copy = s
        // Single-pass fast path for ASCII + Latin-1 Supplement (covers Spanish/European accents):
        // folds accents, lowercases, trims horizontal space and splits tokens without Foundation/ICU.
        let parsed: (String, [ContiguousArray<UInt8>], [UInt64], UInt64)? = copy.withUTF8 { src in
            let count = src.count
            var lo = 0, hi = count
            while lo < hi && (src[lo] == 0x20 || src[lo] == 0x09) { lo += 1 }
            while hi > lo && (src[hi - 1] == 0x20 || src[hi - 1] == 0x09) { hi -= 1 }
            if lo == hi { return ("", [], [], 0) }

            let trimmedCap = hi - lo
            return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: trimmedCap) { normBuf in
                let normPtr = normBuf.baseAddress!
                var needsLowerCopy = lo != 0 || hi != count
                var outLen = 0
                var i = lo
                while i < hi {
                    let rawB = src[i]
                    let b: UInt8
                    if rawB < 0x80 {
                        if rawB >= 65 && rawB <= 90 {
                            needsLowerCopy = true
                            b = rawB &+ 32
                        } else {
                            b = rawB
                        }
                        i += 1
                    } else if rawB == 0xC3, i + 1 < hi {
                        let b2 = src[i + 1]
                        if b2 >= 0x80 && b2 <= 0xBF {
                            let mapped = Fuzzy.latin1Fold[Int(b2 &- 0x80)]
                            if mapped != 0 {
                                needsLowerCopy = true
                                b = Fuzzy.lower(mapped)
                                i += 2
                            } else {
                                return nil
                            }
                        } else {
                            return nil
                        }
                    } else {
                        return nil
                    }
                    normPtr[outLen] = b
                    outLen += 1
                }

                // Split normalized bytes into tokens in exact-sized allocations (no growth reallocs).
                var toks: [ContiguousArray<UInt8>] = []
                toks.reserveCapacity(2)
                var masks: [UInt64] = []
                masks.reserveCapacity(2)
                var totalMask: UInt64 = 0
                var p = 0
                while p < outLen && toks.count < Self.maxTokens {
                    while p < outLen && normPtr[p] == 0x20 { p += 1 }
                    if p >= outLen { break }
                    let start = p
                    var m: UInt64 = 0
                    while p < outLen && normPtr[p] != 0x20 {
                        if p - start < Fuzzy.maxNeedle { m |= Fuzzy.bit(normPtr[p]) }
                        p += 1
                    }
                    let tokLen = min(p - start, Fuzzy.maxNeedle)
                    toks.append(ContiguousArray(UnsafeBufferPointer(start: normPtr + start, count: tokLen)))
                    masks.append(m)
                    totalMask |= m
                }
                let norm = needsLowerCopy
                    ? String(decoding: UnsafeBufferPointer(start: normPtr, count: outLen), as: UTF8.self)
                    : s
                return (norm, toks, masks, totalMask)
            }
        }

        if let (norm, toks, masks, mask) = parsed {
            normalized = norm
            tokens = toks
            self.masks = masks
            self.mask = mask
            return
        }

        normalized = Self.trimHorizontalSpace(Fuzzy.fold(s).lowercased())
        var toks: [ContiguousArray<UInt8>] = []
        var masks: [UInt64] = []
        var totalMask: UInt64 = 0
        for part in normalized.utf8.split(separator: 0x20, omittingEmptySubsequences: true).prefix(Self.maxTokens) {
            let t = ContiguousArray(part.prefix(Fuzzy.maxNeedle))
            var m: UInt64 = 0
            for c in t { m |= Fuzzy.bit(c) }
            toks.append(t)
            masks.append(m)
            totalMask |= m
        }
        tokens = toks
        self.masks = masks
        mask = totalMask
    }

    /// Same as `trimmingCharacters(in: .whitespaces)` (spaces and tabs, not newlines),
    /// without going through Foundation.
    static func trimHorizontalSpace(_ s: String) -> String {
        func isSpace(_ u: Unicode.Scalar) -> Bool { u == "\t" || u.properties.generalCategory == .spaceSeparator }
        let scalars = s.unicodeScalars
        var lo = scalars.startIndex, hi = scalars.endIndex
        while lo < hi, isSpace(scalars[lo]) { lo = scalars.index(after: lo) }
        while hi > lo, isSpace(scalars[scalars.index(before: hi)]) { hi = scalars.index(before: hi) }
        return lo == scalars.startIndex && hi == scalars.endIndex ? s : String(scalars[lo..<hi])
    }
}
