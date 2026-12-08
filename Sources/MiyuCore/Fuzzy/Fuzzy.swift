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
    static let exactBonus: Float = 3.0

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

    /// Accent/width folding so "musica" finds "Música". Plain ASCII (almost every app and
    /// file name) is returned as is, skipping Foundation.
    public static func fold(_ s: String) -> String {
        if s.utf8.allSatisfy({ $0 < 0x80 }) { return s }
        return s.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Appends the search form of `s` (folded, lowercased, at most `maxLen` bytes) to `bytes`
    /// and one bonus code per byte to `codes`. Returns the key's character-bag mask.
    @discardableResult
    static func encode(_ s: String, bytes: inout ContiguousArray<UInt8>, codes: inout ContiguousArray<UInt8>) -> UInt64 {
        var folded = fold(s)
        return folded.withUTF8 { src in
            let n = min(src.count, maxLen)
            var last: UInt8 = 0x2F
            var mask: UInt64 = 0
            for i in 0..<n {
                let c = src[i]
                codes.append(bonusCode(last: last, ch: c))
                let l = lower(c)
                bytes.append(l)
                mask |= bit(l)
                last = c
            }
            return mask
        }
    }
}

/// Precomputed, immutable search form of one string (used for one-off strings such as
/// file names; the catalog uses the denser `KeyIndex`).
public struct SearchKey {
    public let bytes: ContiguousArray<UInt8>   // folded + lowercased UTF-8
    let codes: ContiguousArray<UInt8>          // bonus code per byte
    public let mask: UInt64

    public init(_ s: String) {
        var bytes = ContiguousArray<UInt8>()
        var codes = ContiguousArray<UInt8>()
        mask = Fuzzy.encode(s, bytes: &bytes, codes: &codes)
        self.bytes = bytes
        self.codes = codes
    }
}
