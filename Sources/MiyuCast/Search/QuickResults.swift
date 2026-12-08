import Foundation
import MiyuCore

/// Results computed from the typed text itself: a calculation, a link, a web search.
enum QuickResults {
    static func calculation(_ text: String) -> Item? {
        guard let v = Calculator.evaluate(text) else { return nil }
        let res = Calculator.format(v)
        return Item(id: "calc", title: "= \(res)", subtitle: "\(text)  ·  ↩ copia el resultado", kind: .calc,
                    icon: .orb(symbol: "plus.forwardslash.minus", color: .orange), action: .copy(res))
    }

    static func link(_ text: String) -> Item? {
        urlLike(text).map(link(url:))
    }

    static func link(url: URL) -> Item {
        let host = url.host ?? url.absoluteString
        return Item(id: "url:" + url.absoluteString, title: "Abrir \(url.absoluteString)", subtitle: "Navegador predeterminado", kind: .url,
                    aliases: [host], icon: .orb(symbol: "safari.fill", color: .teal), action: .open(url))
    }

    /// Each search text gets its own id, so the ones you repeat are remembered.
    static func webSearch(_ text: String) -> Item {
        var comps = URLComponents(string: "https://www.google.com/search")!
        comps.queryItems = [URLQueryItem(name: "q", value: text)]
        return Item(id: webPrefix + text.lowercased(), title: "Buscar «\(text)» en Google", subtitle: "Web", kind: .web,
                    aliases: [text], icon: .orb(symbol: "globe", color: .blue), action: .open(comps.url!))
    }

    private static let webPrefix = "web:"

    static func searchText(ofWebID id: String) -> String? {
        id.hasPrefix(webPrefix) ? String(id.dropFirst(webPrefix.count)) : nil
    }

    /// "github.com", "https://…": something that looks like a web address.
    static func urlLike(_ s: String) -> URL? {
        guard !s.contains(" "), s.count > 3 else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return URL(string: s) }
        let parts = s.split(separator: ".")
        guard parts.count >= 2, let tld = parts.last, (2...6).contains(tld.count), tld.allSatisfy(\.isLetter),
              !s.contains("/") || s.firstIndex(of: "/")! > s.firstIndex(of: ".")! else { return nil }
        return URL(string: "https://" + s)
    }
}
