import Foundation

/// How closely a result's name matches what was typed, coarser than the fuzzy score. The final
/// list is ordered by tier first, so "coco" shows Coco.md and "Cocoa…" before apps whose name
/// only holds the letters scattered ("Contactos", "Configuración de Audio MIDI").
/// Spotlight's files are scored apart from the in-memory ranking; the tier is what lets the two
/// lists be compared.
public enum MatchTier: Int, Comparable {
    /// The whole name is what was typed ("sus" → sus.jpg).
    case exact
    /// Every typed word starts a word of the name, or spells its initials ("vsc" → Visual Studio Code).
    case wordStart
    /// Every typed word appears in the name, but inside a word.
    case substring
    /// Only scattered letters match.
    case scattered

    public static func < (a: MatchTier, b: MatchTier) -> Bool { a.rawValue < b.rawValue }

    /// Best tier over the item's title and aliases (and the name without its extension for files).
    public static func of(_ item: Item, typed q: Query) -> MatchTier {
        let typed = q.normalized
        let tokens = typed.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return .scattered }
        var names = item.searchTexts
        if item.kind == .file || item.kind == .folder {
            let stem = (item.title as NSString).deletingPathExtension
            if !stem.isEmpty, stem != item.title { names.append(stem) }
        }
        var best = MatchTier.scattered
        for name in names {
            best = min(best, tier(of: name, typed: typed, tokens: tokens))
            if best == .exact { break }
        }
        return best
    }

    static func tier(of name: String, typed: String, tokens: [String]) -> MatchTier {
        let folded = Fuzzy.fold(name)
        let lower = folded.lowercased()
        if lower.trimmingCharacters(in: .whitespaces) == typed { return .exact }
        let words = Self.words(folded)
        let initials = String(words.compactMap(\.first))
        var worst = MatchTier.exact
        for token in tokens {
            let t: MatchTier
            if words.contains(where: { $0.hasPrefix(token) }) || (token.count >= 2 && initials.hasPrefix(token)) {
                t = .wordStart
            } else if lower.contains(token) {
                t = .substring
            } else {
                t = .scattered
            }
            worst = max(worst, t)
        }
        return max(worst, .wordStart)
    }

    /// Lowercased words: split on anything that is not a letter or digit, and on camelCase humps
    /// ("TextEdit" → text, edit).
    public static func words(_ s: String) -> [String] {
        var out: [String] = []
        var current = ""
        var prevLower = false
        for ch in s {
            guard ch.isLetter || ch.isNumber else {
                if !current.isEmpty { out.append(current); current = "" }
                prevLower = false
                continue
            }
            if ch.isUppercase, prevLower, !current.isEmpty { out.append(current); current = "" }
            current += ch.lowercased()
            prevLower = ch.isLowercase
        }
        if !current.isEmpty { out.append(current) }
        return out
    }
}
