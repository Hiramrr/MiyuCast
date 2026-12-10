import Foundation
import MiyuCore

/// "Tema: Terminal", "Vista compacta"…: change the look from the launcher itself; it reopens at
/// once with the new look. Browsing these results previews the look in the same window, so this
/// is also where an item is read back into the settings it would apply.
enum AppearanceCommands {
    private static let themePrefix = "theme:"
    private static let densityPrefix = "density:"

    static var all: [Item] { themes + densities }

    static var themeCount: Int { ThemeID.allCases.count }

    static func isTheme(_ item: Item) -> Bool { item.id.hasPrefix(themePrefix) }

    /// True when a word of the (normalized) query is "tema", "temas", "theme" or "themes",
    /// or is on its way there with at least four letters ("tema", "them").
    static func queryAsksForThemes(_ normalized: String) -> Bool {
        normalized.split(separator: " ").contains { word in
            word.count >= 4 && ["temas", "themes"].contains { $0.hasPrefix(word) }
        }
    }

    private static var themes: [Item] {
        ThemeID.allCases.map { id in
            Item(id: themePrefix + id.rawValue, title: "Tema: \(id.name)", subtitle: id.subtitle, kind: .command,
                 aliases: ["tema " + id.name, "theme " + id.rawValue, "apariencia"] + id.searchAliases,
                 icon: .orb(symbol: "paintpalette.fill", color: .purple),
                 action: .run { Appearance.update(reopen: true) { $0.theme = id } })
        }
    }

    private static var densities: [Item] {
        Density.allCases.map { d in
            Item(id: densityPrefix + d.rawValue, title: "Vista \(d.name.lowercased())", subtitle: "Apariencia de MiyuCast · alto de las filas",
                 kind: .command, aliases: ["densidad " + d.name, d == .compact ? "compact" : "comfortable"],
                 icon: .orb(symbol: d == .compact ? "list.dash" : "list.bullet.rectangle", color: .purple),
                 action: .run { Appearance.update(reopen: true) { $0.density = d } })
        }
    }

    /// The settings `item` would apply, or nil when it is not an appearance command.
    static func settings(for item: Item) -> Appearance.Settings? {
        var s = Appearance.savedSettings
        if item.id.hasPrefix(themePrefix), let id = ThemeID(rawValue: String(item.id.dropFirst(themePrefix.count))) {
            s.theme = id
        } else if item.id.hasPrefix(densityPrefix), let d = Density(rawValue: String(item.id.dropFirst(densityPrefix.count))) {
            s.density = d
        } else {
            return nil
        }
        return s
    }
}
