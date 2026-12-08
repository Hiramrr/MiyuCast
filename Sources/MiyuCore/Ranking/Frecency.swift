import Foundation

/// Learns from what you open: frecency (frequency × recency, Firefox style) plus
/// a "query memory" that remembers which result you picked for each typed prefix,
/// so "c" becomes *your* Chrome (or Calendar) after a couple of uses.
public final class Frecency {
    private let defaults: UserDefaults
    private var uses: [String: [Double]]            // id -> [count, lastUsedEpoch]
    private var learned: [String: [String: Int]]    // query prefix -> id -> picks
    private var boostCache: [String: Float] = [:]
    private var dirty = false

    static let usesKey = "uses"
    static let learnedKey = "learned"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        uses = defaults.dictionary(forKey: Self.usesKey) as? [String: [Double]] ?? [:]
        learned = defaults.dictionary(forKey: Self.learnedKey) as? [String: [String: Int]] ?? [:]
        rebuild()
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
        dirty = false
    }
}
