import Foundation
import MiyuCore

/// Results computed from the typed text itself: a calculation, a unit conversion, a link,
/// a quick web bang (`gh …`, `yt …`, `w …`, also with "!": `!imagen gatos`, `!wiki …`, `!dic …`) or a
/// fallback Google search.
enum QuickResults {
    static func calculation(_ text: String) -> Item? {
        guard let v = Calculator.evaluate(text) else { return nil }
        let res = Calculator.format(v)
        return Item(id: "calc", title: "= \(res)", subtitle: "\(text)  ·  ↩ copia · Tab encadena", kind: .calc,
                    icon: .orb(symbol: "plus.forwardslash.minus", color: .orange), action: .copy(res))
    }

    static func conversion(_ text: String) -> Item? {
        guard let r = UnitConverter.convert(text) else { return nil }
        return Item(id: "conv", title: "= \(r.display)", subtitle: "\(r.sourceLabel)  ·  ↩ copia · Tab encadena",
                    kind: .calc, icon: .orb(symbol: "arrow.left.arrow.right", color: .orange),
                    action: .copy(r.formattedValue))
    }

    private struct WebBang {
        let prefixes: [String]
        let name: String
        let icon: IconSpec
        let url: (String) -> URL?
    }

    private static let bangs: [WebBang] = [
        WebBang(prefixes: ["g", "google"], name: "Google", icon: .logo("google")) {
            queryURL("https://www.google.com/search", param: "q", value: $0)
        },
        WebBang(prefixes: ["imagen", "imagenes", "imágenes", "img", "i"], name: "Imágenes de Google", icon: .logo("google")) {
            var comps = URLComponents(string: "https://www.google.com/search")!
            comps.queryItems = [URLQueryItem(name: "q", value: $0), URLQueryItem(name: "udm", value: "2")]   // udm=2: Images tab
            return comps.url
        },
        WebBang(prefixes: ["w", "wiki", "wikipedia"], name: "Wikipedia", icon: .logo("wikipedia")) {
            queryURL("https://\(WikipediaSearch.language).wikipedia.org/w/index.php", param: "search", value: $0)
        },
        WebBang(prefixes: ["gh", "github"], name: "GitHub", icon: .logo("github")) {
            queryURL("https://github.com/search", param: "q", value: $0)
        },
        WebBang(prefixes: ["yt", "youtube"], name: "YouTube", icon: .logo("youtube")) {
            queryURL("https://www.youtube.com/results", param: "search_query", value: $0)
        },
        WebBang(prefixes: ["d", "ddg"], name: "DuckDuckGo", icon: .logo("duckduckgo")) {
            queryURL("https://duckduckgo.com/", param: "q", value: $0)
        },
        WebBang(prefixes: ["m", "maps"], name: "Mapas", icon: .file("/System/Applications/Maps.app")) {
            queryURL("maps://", param: "q", value: $0)
        },
        WebBang(prefixes: ["tr", "trad"], name: "Traductor", icon: .logo("translate")) {
            var comps = URLComponents(string: "https://translate.google.com/")!
            comps.queryItems = [
                URLQueryItem(name: "sl", value: "auto"),
                URLQueryItem(name: "tl", value: "es"),
                URLQueryItem(name: "text", value: $0),
            ]
            return comps.url
        },
        WebBang(prefixes: ["dic", "diccionario", "def"], name: "Diccionario", icon: .file("/System/Applications/Dictionary.app")) {
            DictionaryLookup.url(for: $0)
        },
    ]

    /// Prefixes added with the "!" commands, which plain text must not trigger.
    private static let exclamationOnly: Set<String> = ["imagen", "imagenes", "imágenes", "img", "i", "google", "wikipedia",
                                                       "diccionario", "def"]

    private static func queryURL(_ base: String, param: String, value: String) -> URL? {
        var comps = URLComponents(string: base)
        comps?.queryItems = [URLQueryItem(name: param, value: value)]
        return comps?.url
    }

    struct BuiltInBangInfo {
        let prefixes: [String]
        let name: String
        let example: String
    }

    static var builtInBangsInfo: [BuiltInBangInfo] {
        [
            BuiltInBangInfo(prefixes: ["g"], name: "Google", example: "g swift appkit"),
            BuiltInBangInfo(prefixes: ["gh", "github"], name: "GitHub", example: "gh miyucast"),
            BuiltInBangInfo(prefixes: ["yt", "youtube"], name: "YouTube", example: "yt lofi"),
            BuiltInBangInfo(prefixes: ["imagen", "img", "i"], name: "Imágenes de Google", example: "!imagen gatos"),
            BuiltInBangInfo(prefixes: ["w", "wiki", "wikipedia"], name: "Wikipedia", example: "!wiki alan turing"),
            BuiltInBangInfo(prefixes: ["dic", "diccionario", "def"], name: "Diccionario", example: "!dic efímero"),
            BuiltInBangInfo(prefixes: ["d", "ddg"], name: "DuckDuckGo", example: "d macos"),
            BuiltInBangInfo(prefixes: ["m", "maps"], name: "Mapas", example: "maps reforma"),
            BuiltInBangInfo(prefixes: ["tr", "trad"], name: "Traductor", example: "tr hello world"),
        ]
    }

    /// Quick web shortcuts triggered by a short prefix + space (e.g. "gh swift", "yt lofi", "w alan turing").
    /// The prefix may start with "!" ("!imagen gatos", "!wiki alan turing").
    static func webBang(_ text: String) -> Item? {
        guard let space = text.firstIndex(of: " ") else { return nil }
        var prefix = text[..<space].lowercased()
        let exclaimed = prefix.hasPrefix("!")
        if exclaimed { prefix.removeFirst() }
        // Whole words like "imagen" only act with "!": "imagen de perfil" still finds the file.
        if !exclaimed, exclamationOnly.contains(prefix) { return nil }
        let query = text[text.index(after: space)...].trimmingCharacters(in: .whitespaces)
        guard !prefix.isEmpty, !query.isEmpty else { return nil }
        if let custom = Preferences.customWebBangs.first(where: { $0.prefix.lowercased() == prefix }),
           let url = custom.url(for: query) {
            return Item(
                id: "bang:\(custom.name.lowercased()):\(query.lowercased())",
                title: "Buscar «\(query)» en \(custom.name)",
                subtitle: "Atajo \(prefix) · \(custom.name)",
                kind: .web,
                aliases: [text, query],
                icon: .orb(symbol: "globe", color: .blue),
                action: .open(url)
            )
        }
        guard let bang = bangs.first(where: { $0.prefixes.contains(prefix) }),
              let url = bang.url(query) else { return nil }
        return Item(
            id: "bang:\(bang.name.lowercased()):\(query.lowercased())",
            title: "Buscar «\(query)» en \(bang.name)",
            subtitle: "Atajo \(prefix) · \(bang.name)",
            kind: .web,
            aliases: [text, query],
            icon: bang.icon,
            action: .open(url)
        )
    }

    /// "!imagen gatos", "!wiki alan turing", "!dic efímero": searches whose results MiyuCast shows
    /// itself (only with "!"; "w alan turing" still just opens the browser, "dic …" Diccionario).
    static func inlineLookup(_ text: String) -> (source: WebLookup.Source, query: String)? {
        guard text.hasPrefix("!"), let space = text.firstIndex(of: " ") else { return nil }
        let prefix = text[text.index(after: text.startIndex)..<space].lowercased()
        let query = text[space...].trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, let bang = bangs.first(where: { $0.prefixes.contains(prefix) }),
              !Preferences.customWebBangs.contains(where: { $0.prefix.lowercased() == prefix }) else { return nil }
        switch bang.name {
        case "Imágenes de Google": return (.images, query)
        case "Wikipedia": return (.wikipedia, query)
        case "Diccionario": return (.dictionary, query)
        default: return nil
        }
    }

    /// What "!" offers while the bang is still being typed ("!", "!ima"): one row per bang
    /// (built in and custom) whose name starts with it. ↩ or Tab puts "!imagen " in the field.
    static func bangSuggestions(_ text: String) -> [Item]? {
        guard text.hasPrefix("!"), !text.contains(" ") else { return nil }
        let typed = text.dropFirst().lowercased()
        var out: [Item] = []
        for bang in bangs {
            guard let name = bang.prefixes.first(where: { $0.hasPrefix(typed) }) else { continue }
            // With nothing typed yet, show each bang by its word ("!imagen"), not its letter ("!i").
            let word = bang.prefixes.first { $0.count >= 3 } ?? name
            out.append(bangHint(name: typed.isEmpty ? word : name, title: bang.name, icon: bang.icon))
        }
        for custom in Preferences.customWebBangs where custom.prefix.lowercased().hasPrefix(typed) {
            out.append(bangHint(name: custom.prefix.lowercased(), title: custom.name, icon: .orb(symbol: "globe", color: .blue)))
        }
        return out
    }

    static let bangHintPrefix = "banghint:"

    private static func bangHint(name: String, title: String, icon: IconSpec) -> Item {
        Item(id: bangHintPrefix + name, title: "!\(name)", subtitle: "Buscar en \(title) · escribe lo que buscas después",
             kind: .web, aliases: [title], icon: icon, action: .copy("!\(name) "))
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
    static func webSearch(_ text: String) -> Item? {
        let engine = Preferences.defaultSearchEngine
        guard let url = engine.url(for: text) else { return nil }
        return Item(id: webPrefix + text.lowercased(), title: "Buscar «\(text)» en \(engine.name)", subtitle: "Web", kind: .web,
                    aliases: [text], icon: engine.logo.map(IconSpec.logo) ?? .orb(symbol: "globe", color: .blue), action: .open(url))
    }

    private static let webPrefix = "web:"

    static func searchText(ofWebID id: String) -> String? {
        id.hasPrefix(webPrefix) ? String(id.dropFirst(webPrefix.count)) : nil
    }

    /// "github.com", "github.com/user/repo", "https://…": something that looks like a web address.
    static func urlLike(_ s: String) -> URL? {
        guard !s.contains(where: \.isWhitespace), s.count > 3 else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") {
            guard let url = URL(string: s), let host = url.host, !host.isEmpty else { return nil }
            return url
        }
        let authority = s.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let host = authority.prefix { $0 != ":" }
        guard !host.isEmpty, !host.hasPrefix("."), !host.hasSuffix("."), !host.contains("..") else { return nil }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let tld = parts.last, (2...6).contains(tld.count), tld.allSatisfy(\.isLetter) else { return nil }
        guard let url = URL(string: "https://" + s), let urlHost = url.host, !urlHost.isEmpty else { return nil }
        return url
    }
}
