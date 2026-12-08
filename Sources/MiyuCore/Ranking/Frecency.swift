import Foundation

/// A result that does not live in the in-memory catalog (a file, folder, link or web search),
/// saved when it is opened so it can be offered again instantly, without asking Spotlight.
public struct RememberedItem: Codable, Equatable {
    public enum Kind: String, Codable { case file, folder, url, web }

    public let id: String
    public let title: String
    public let subtitle: String
    public let kind: Kind
    /// Path for files and folders, URL for links and web searches.
    public let target: String
    /// What was searched (web searches), so it can be found by that text too.
    public let query: String?

    public init(id: String, title: String, subtitle: String, kind: Kind, target: String, query: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.target = target
        self.query = query
    }
}

/// Learns from what you open: frecency (frequency × recency, Firefox style) plus
/// a "query memory" that remembers which result you picked for each typed prefix,
/// so "c" becomes *your* Chrome (or Calendar) after a couple of uses. Files, links and web
/// searches you open are remembered too (`RememberedItem`).
public final class Frecency {
    private let defaults: UserDefaults
    private var uses: [String: [Double]]            // id -> [count, lastUsedEpoch]
    private var learned: [String: [String: Int]]    // query prefix -> id -> picks
    private var remembered: [String: RememberedItem]
    private var boostCache: [String: Float] = [:]
    private var dirty = false

    static let usesKey = "uses"
    static let learnedKey = "learned"
    static let rememberedKey = "remembered"
    /// Remembered results kept in the catalog (the most used ones).
    public static let maxRemembered = 300

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        uses = defaults.dictionary(forKey: Self.usesKey) as? [String: [Double]] ?? [:]
        learned = defaults.dictionary(forKey: Self.learnedKey) as? [String: [String: Int]] ?? [:]
        remembered = defaults.data(forKey: Self.rememberedKey)
            .flatMap { try? JSONDecoder().decode([String: RememberedItem].self, from: $0) } ?? [:]
        rebuild()
    }

    /// Keeps what is needed to show this result again. Call it together with `record`.
    public func remember(_ item: RememberedItem) {
        guard remembered[item.id] != item else { return }
        remembered[item.id] = item
        dirty = true
    }

    /// Whether `id` shows up in "most used" or gets a learned boost.
    public func hasHistory(_ id: String) -> Bool {
        uses[id] != nil || remembered[id] != nil
    }

    /// Drops everything learned about `id`: its uses, what was picked it for each typed
    /// prefix, and the remembered result (used when the user removes it, or a file is gone).
    public func forget(_ id: String) {
        var changed = remembered.removeValue(forKey: id) != nil
        changed = uses.removeValue(forKey: id) != nil || changed
        for (prefix, picks) in learned where picks[id] != nil {
            var m = picks
            m[id] = nil
            learned[prefix] = m.isEmpty ? nil : m
            changed = true
        }
        guard changed else { return }
        dirty = true
        rebuild()
    }

    /// Forgets the whole history.
    public func forgetAll() {
        uses = [:]
        learned = [:]
        remembered = [:]
        dirty = true
        rebuild()
    }

    /// Every id with a usage history.
    public var recordedIDs: [String] { Array(uses.keys) }

    /// Remembered results, most used first.
    public var rememberedItems: [RememberedItem] {
        Array(remembered.values.sorted { boost($0.id) > boost($1.id) }.prefix(Self.maxRemembered))
    }

    private func weight(age: Double) -> Double {
        let days = age / 86400
        switch days {
        case ..<4: return 1.0
        case ..<14: return 0.7
        case ..<31: return 0.5
        case ..<90: return 0.3
        default: return 0.1
        }
    }

    private func rebuild() {
        let now = Date().timeIntervalSince1970
        var c: [String: Float] = [:]
        c.reserveCapacity(uses.count)
        for (id, v) in uses where v.count == 2 {
            let f = v[0] * weight(age: now - v[1])
            c[id] = Float(min(1.6, log2(1 + f) * 0.45))
        }
        boostCache = c
    }

    @inline(__always) public func boost(_ id: String) -> Float { boostCache[id] ?? 0 }

    /// How many times each item was picked after typing exactly `query` (looked up once per search).
    public func picks(for query: String) -> [String: Int]? {
        query.isEmpty ? nil : learned[query]
    }

    public static func learnedBoost(picks: Int) -> Float { Float(min(picks, 4)) * 0.6 }

    public func learnedBoost(_ query: String, _ id: String) -> Float {
        guard let n = picks(for: query)?[id] else { return 0 }
        return Self.learnedBoost(picks: n)
    }

    public func record(id: String, query: String) {
        let now = Date().timeIntervalSince1970
        var v = uses[id] ?? [0, now]
        v[0] += 1; v[1] = now
        uses[id] = v
        if !query.isEmpty {
            var prefix = ""
            for ch in query.prefix(16) {
                prefix.append(ch)
                if ch == " " { continue }
                var m = learned[prefix] ?? [:]
                m[id, default: 0] += 1
                if m.count > 6, let worst = m.min(by: { $0.value < $1.value })?.key { m[worst] = nil }
                learned[prefix] = m
            }
            if learned.count > 3000 { learned = learned.filter { _ in Bool.random() } }
        }
        if uses.count > 2000 {
            uses = uses.filter { now - $0.value[1] < 180 * 86400 }
            remembered = remembered.filter { uses[$0.key] != nil }
        }
        dirty = true
        rebuild()
    }

    public func top(_ n: Int) -> [String] {
        boostCache.sorted { $0.value > $1.value }.prefix(n).map(\.key)
    }

    public func saveIfNeeded() {
        guard dirty else { return }
        defaults.set(uses, forKey: Self.usesKey)
        defaults.set(learned, forKey: Self.learnedKey)
        if let data = try? JSONEncoder().encode(remembered) { defaults.set(data, forKey: Self.rememberedKey) }
        dirty = false
    }
}
