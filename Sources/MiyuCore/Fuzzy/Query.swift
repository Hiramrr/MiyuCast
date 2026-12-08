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
        normalized = Self.trimHorizontalSpace(Fuzzy.fold(s).lowercased())
        var toks: [ContiguousArray<UInt8>] = []
        var masks: [UInt64] = []
        for part in normalized.utf8.split(separator: 0x20, omittingEmptySubsequences: true).prefix(Self.maxTokens) {
            let t = ContiguousArray(part.prefix(Fuzzy.maxNeedle))
            var m: UInt64 = 0
            for c in t { m |= Fuzzy.bit(c) }
            toks.append(t)
            masks.append(m)
        }
        tokens = toks
        self.masks = masks
        mask = masks.reduce(0, |)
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
