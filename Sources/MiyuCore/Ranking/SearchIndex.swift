/// Immutable snapshot of everything searchable in memory (apps, commands, settings),
/// with all their titles and aliases packed into one `KeyIndex`.
public struct SearchIndex {
    public let items: [Item]
    let keys: KeyIndex
    /// Key position of each item's title (aliases follow it).
    private let titleKeys: [Int]
    private let byID: [String: Int]

    /// Aliases rank slightly below a title match of the same quality.
    public static let aliasPenalty: Float = 0.15

    public init(items: [Item]) {
        self.items = items
        var keys = KeyIndex(reservingKeys: items.count * 2, bytes: items.count * 32)
        var titleKeys: [Int] = []
        titleKeys.reserveCapacity(items.count)
        for (g, item) in items.enumerated() {
            for (k, text) in item.searchTexts.enumerated() {
                let pos = keys.append(text, group: g, penalty: k == 0 ? 0 : Self.aliasPenalty)
                if k == 0 { titleKeys.append(pos) }
            }
        }
        self.keys = keys
        self.titleKeys = titleKeys
        byID = Dictionary(items.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
    }

    public var count: Int { items.count }

    public func item(id: String) -> Item? { byID[id].map { items[$0] } }

    /// Title key of `item` if this exact item is in the index.
    func titleKey(of item: Item) -> Int? {
        guard let g = byID[item.id], items[g] === item else { return nil }
        return titleKeys[g]
    }
}
