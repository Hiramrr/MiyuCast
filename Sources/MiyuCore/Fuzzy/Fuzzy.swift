import Foundation

/// Fuzzy matching based on the fzy algorithm (John Hawthorn): a Smith-Waterman style
/// dynamic program with affine gap penalties and bonuses for matches at word starts,
/// after separators and on camelCase humps. It is the same family fzf v2 / nucleo use and
/// produces the "it found what I meant" ranking (vsc → Visual Studio Code).
///
/// Speed tricks (see `FuzzyMatcher` and `KeyIndex`):
///  1. Every key stores a 64-bit "character bag" mask. A key missing any query letter is
///     rejected with one AND instruction, before touching its bytes.
///  2. A linear subsequence scan rejects the rest of the non-matches.
///  3. Only real matches pay for the O(n·m) DP, which runs on reusable rows (no allocation
///     per keystroke). Bonuses are precomputed once per key, as 1-byte codes.
///  4. Positions for highlighting are computed only for the rows on screen.
public enum Fuzzy {
    public static let maxLen = 128
    public static let maxNeedle = 32

    static let gapLeading: Float = -0.005
    static let gapTrailing: Float = -0.005
    static let gapInner: Float = -0.01
    static let consecutive: Float = 1.0
    static let prefixBonus: Float = 1.0
    public static let exactBonus: Float = 3.0

    /// Bonus for a match at each position. Keys store a 1-byte index into this table
    /// instead of a 4-byte Float.
    static let bonusValues: [Float] = [0, 0.9, 0.6, 0.8, 0.7, 0.4]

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

    /// Index into `bonusValues` for a match on `ch` preceded by `last`.
    @inline(__always) static func bonusCode(last: UInt8, ch: UInt8) -> UInt8 {
        guard isWordChar(ch) else { return 0 }
        if last == 0x2F || last == 0x5C { return 1 }                          // after / or \
        if last == 0x2E { return 2 }                                          // after .
        if !isWordChar(last) { return 3 }                                     // after space - _ ( etc.
        if ch >= 65 && ch <= 90 && last >= 97 && last <= 122 { return 4 }     // camelCase
        if ch >= 48 && ch <= 57 && !(last >= 48 && last <= 57) { return 5 }   // "Office2024"
        return 0
    }

    /// Fast folding table for UTF-8 Latin-1 Supplement (0xC3 0x80...0xBF → ASCII letter, 0 = fallback).
    /// Matches Foundation's `.diacriticInsensitive`/`.widthInsensitive` and Rust's NFD folding 1:1.
    static let latin1Fold: [UInt8] = [
        // 0x80..0x8F: À Á Â Ã Ä Å Æ Ç È É Ê Ë Ì Í Î Ï
        0x41, 0x41, 0x41, 0x41, 0x41, 0x41, 0,    0x43, 0x45, 0x45, 0x45, 0x45, 0x49, 0x49, 0x49, 0x49,
        // 0x90..0x9F: Ð Ñ Ò Ó Ô Õ Ö × Ø Ù Ú Û Ü Ý Þ ß
        0,    0x4E, 0x4F, 0x4F, 0x4F, 0x4F, 0x4F, 0,    0,    0x55, 0x55, 0x55, 0x55, 0x59, 0,    0,
        // 0xA0..0xAF: à á â ã ä å æ ç è é ê ë ì í î ï
        0x61, 0x61, 0x61, 0x61, 0x61, 0x61, 0,    0x63, 0x65, 0x65, 0x65, 0x65, 0x69, 0x69, 0x69, 0x69,
        // 0xB0..0xBF: ð ñ ò ó ô õ ö ÷ ø ù ú û ü ý þ ÿ
        0,    0x6E, 0x6F, 0x6F, 0x6F, 0x6F, 0x6F, 0,    0,    0x75, 0x75, 0x75, 0x75, 0x79, 0,    0x79,
    ]

    /// Accent/width folding so "musica" finds "Música". Plain ASCII (almost every app and
    /// file name) is returned as is; common Latin-1 accents fold in-place without Foundation.
    public static func fold(_ s: String) -> String {
        var copy = s
        let folded: String? = copy.withUTF8 { src in
            var hasNonASCII = false
            for i in 0..<src.count where src[i] >= 0x80 { hasNonASCII = true; break }
            if !hasNonASCII { return s }

            var out = [UInt8]()
            out.reserveCapacity(src.count)
            var i = 0
            while i < src.count {
                let b = src[i]
                if b < 0x80 {
                    out.append(b)
                    i += 1
                } else if b == 0xC3, i + 1 < src.count {
                    let b2 = src[i + 1]
                    if b2 >= 0x80 && b2 <= 0xBF {
                        let mapped = latin1Fold[Int(b2 &- 0x80)]
                        if mapped != 0 {
                            out.append(mapped)
                            i += 2
                            continue
                        }
                    }
                    return nil
                } else {
                    return nil
                }
            }
            return String(decoding: out, as: UTF8.self)
        }
        return folded ?? s.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    @inline(__always)
    private static func encodeUTF8(_ src: UnsafeBufferPointer<UInt8>, bytes: inout ContiguousArray<UInt8>,
                                   codes: inout ContiguousArray<UInt8>) -> UInt64 {
        let n = min(src.count, maxLen)
        if n == 0 { return 0 }
        return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: n * 2) { tmp in
            let bPtr = tmp.baseAddress!
            let cPtr = bPtr + n
            var last: UInt8 = 0x2F
            var mask: UInt64 = 0
            for i in 0..<n {
                let c = src[i]
                cPtr[i] = bonusCode(last: last, ch: c)
                let l = lower(c)
                bPtr[i] = l
                mask |= bit(l)
                last = c
            }
            bytes.append(contentsOf: UnsafeBufferPointer(start: bPtr, count: n))
            codes.append(contentsOf: UnsafeBufferPointer(start: cPtr, count: n))
            return mask
        }
    }

    /// Appends the search form of `s` (folded, lowercased, at most `maxLen` bytes) to `bytes`
    /// and one bonus code per byte to `codes`. Returns the key's character-bag mask.
    @discardableResult
    static func encode(_ s: String, bytes: inout ContiguousArray<UInt8>, codes: inout ContiguousArray<UInt8>) -> UInt64 {
        var copy = s
        let fastMask: UInt64? = copy.withUTF8 { src in
            let maxCount = src.count
            let maxWrite = min(maxCount, maxLen)
            if maxWrite == 0 { return 0 }
            return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: maxWrite * 2) { tmp in
                let bPtr = tmp.baseAddress!
                let cPtr = bPtr + maxWrite
                var last: UInt8 = 0x2F
                var mask: UInt64 = 0
                var i = 0
                var written = 0
                while i < maxCount && written < maxLen {
                    let b = src[i]
                    let c: UInt8
                    if b < 0x80 {
                        c = b
                        i += 1
                    } else if b == 0xC3, i + 1 < maxCount {
                        let b2 = src[i + 1]
                        if b2 >= 0x80 && b2 <= 0xBF {
                            let mapped = latin1Fold[Int(b2 &- 0x80)]
                            if mapped != 0 {
                                c = mapped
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
                    cPtr[written] = bonusCode(last: last, ch: c)
                    let l = lower(c)
                    bPtr[written] = l
                    mask |= bit(l)
                    last = c
                    written += 1
                }
                bytes.append(contentsOf: UnsafeBufferPointer(start: bPtr, count: written))
                codes.append(contentsOf: UnsafeBufferPointer(start: cPtr, count: written))
                return mask
            }
        }
        if let fastMask { return fastMask }
        // Fallback for non-Latin-1 Unicode (CJK, fullwidth, combining marks, ß/æ/ø…).
        var folded = s.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
        return folded.withUTF8 { encodeUTF8($0, bytes: &bytes, codes: &codes) }
    }
}
