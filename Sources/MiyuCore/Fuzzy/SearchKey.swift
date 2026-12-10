import Foundation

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
