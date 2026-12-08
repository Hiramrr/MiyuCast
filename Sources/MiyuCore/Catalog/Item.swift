import Foundation

public enum ItemKind {
    case app, command, setting, file, folder, calc, web, url

    public var label: String {
        switch self {
        case .app: return "App"
        case .command: return "Comando"
        case .setting: return "Ajuste"
        case .file: return "Archivo"
        case .folder: return "Carpeta"
        case .calc: return "Cálculo"
        case .web: return "Web"
        case .url: return "Enlace"
        }
    }

    /// Small prior so apps win ties against commands and files.
    public var weight: Float {
        switch self {
        case .app: return 0.3
        case .command: return 0.05
        case .setting: return 0
        case .file: return -0.3
        case .folder: return -0.2
        default: return 0
        }
    }

    /// Whether opening it teaches frecency (one-off results like a calculation do not).
    public var remembers: Bool {
        switch self {
        case .calc, .web, .url: return false
        default: return true
        }
    }
}

public enum OrbColor {
    case blue, red, yellow, green, purple, orange, graphite, teal, pink

    public var colors: (dark: UInt32, light: UInt32) {
        switch self {
        case .blue: return (0x1C56C8, 0x8CCBFF)
        case .red: return (0xA81E17, 0xFF8F80)
        case .yellow: return (0xB06F00, 0xFFE680)
        case .green: return (0x26801A, 0xA6F07F)
        case .purple: return (0x5B27A8, 0xCDA4FF)
        case .orange: return (0xB84C06, 0xFFBE7A)
        case .graphite: return (0x4D5762, 0xCFD6DE)
        case .teal: return (0x0B7482, 0x86EAF5)
        case .pink: return (0xAA1F66, 0xFFA6D2)
        }
    }
}

public enum IconSpec {
    case file(String)
    case thumbnail(String)   // Quick Look preview of the file's content (images, PDFs, videos…)
    case orb(symbol: String, color: OrbColor)

    public var cacheKey: String {
        switch self {
        case .file(let p): return p
        case .thumbnail(let p): return "thumb:" + p
        case .orb(let s, let c): return "orb:\(s):\(c)"
        }
    }
}

public enum Action {
    case openApp(URL)
    case open(URL)
    case run(() -> Void)
    case copy(String)
}

/// One search result: an app, command, settings pane, file, calculation…
public final class Item {
    public let id: String
    public let title: String
    public let subtitle: String
    public let kind: ItemKind
    /// What the item can be found by: the title first, then aliases (no case-insensitive repeats).
    public let searchTexts: [String]
    public let icon: IconSpec
    public let action: Action
    public let path: String?

    public init(id: String, title: String, subtitle: String, kind: ItemKind, aliases: [String] = [],
                icon: IconSpec, action: Action, path: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        var texts = [title]
        var seen: Set<String> = [title.lowercased()]
        for a in aliases where seen.insert(a.lowercased()).inserted { texts.append(a) }
        self.searchTexts = texts
        self.icon = icon
        self.action = action
        self.path = path
    }
}
