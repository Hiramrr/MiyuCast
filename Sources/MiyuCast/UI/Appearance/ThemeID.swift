import Foundation

/// Every theme the user can pick. The renderer for each one is built by `ThemeFactory`.
enum ThemeID: String, CaseIterable {
    // Clásicos macOS
    case aqua, aquaGraphite, platinum
    // Artesanales con identidad propia
    case archivo, archivoLight, archivoDark, papel, estudio, cianotipo, medianoche, terminal
    // Modernos translúcidos
    case system, modernLight, modernDark
    // Paletas cuidadas
    case nord, catppuccinLatte, catppuccinMocha, rosePine, rosePineDawn, tokyoNight
    case gruvboxLight, gruvboxDark, kanagawa, everforest, dracula, solarizedLight, solarizedDark

    enum Group: CaseIterable {
        case classics, crafted, modern, palettes

        var title: String {
            switch self {
            case .classics: return "Clásicos"
            case .crafted: return "Artesanales"
            case .modern: return "Modernos"
            case .palettes: return "Paletas"
            }
        }
    }

    var group: Group {
        switch self {
        case .aqua, .aquaGraphite, .platinum:
            return .classics
        case .archivo, .archivoLight, .archivoDark, .papel, .estudio, .cianotipo, .medianoche, .terminal:
            return .crafted
        case .system, .modernLight, .modernDark:
            return .modern
        case .nord, .catppuccinLatte, .catppuccinMocha, .rosePine, .rosePineDawn, .tokyoNight,
             .gruvboxLight, .gruvboxDark, .kanagawa, .everforest, .dracula, .solarizedLight, .solarizedDark:
            return .palettes
        }
    }

    var name: String {
        switch self {
        case .aqua: return "Aqua"
        case .aquaGraphite: return "Aqua Grafito"
        case .platinum: return "Platinum (Mac OS 9)"
        case .archivo: return "Archivo (claro u oscuro según el sistema)"
        case .archivoLight: return "Archivo claro"
        case .archivoDark: return "Archivo oscuro"
        case .papel: return "Papel (editorial)"
        case .estudio: return "Estudio (industrial)"
        case .cianotipo: return "Cianotipo (plano técnico)"
        case .medianoche: return "Medianoche (cristal oscuro)"
        case .terminal: return "Terminal"
        case .system: return "Moderno (claro u oscuro según el sistema)"
        case .modernLight: return "Moderno claro"
        case .modernDark: return "Moderno oscuro"
        case .nord: return "Nord"
        case .catppuccinLatte: return "Catppuccin Latte"
        case .catppuccinMocha: return "Catppuccin Mocha"
        case .rosePine: return "Rosé Pine"
        case .rosePineDawn: return "Rosé Pine Dawn"
        case .tokyoNight: return "Tokyo Night"
        case .gruvboxLight: return "Gruvbox claro"
        case .gruvboxDark: return "Gruvbox oscuro"
        case .kanagawa: return "Kanagawa"
        case .everforest: return "Everforest"
        case .dracula: return "Dracula"
        case .solarizedLight: return "Solarized claro"
        case .solarizedDark: return "Solarized oscuro"
        }
    }

    var subtitle: String {
        switch self {
        case .aqua: return "Clásico Mac OS X · gel azul y rayas finas"
        case .aquaGraphite: return "Clásico Mac OS X · gel grafito"
        case .platinum: return "Clásico Mac OS 9 · biseles y lavanda"
        case .archivo, .archivoLight, .archivoDark: return "Papel con grano, Katagami y botones de caramelo"
        case .papel: return "Papel cálido de archivo, serif y marcador bermellón"
        case .estudio: return "Chasis mate estilo Braun, visor oscuro y LED naranja"
        case .cianotipo: return "Plano arquitectónico azul prusia con retícula técnica"
        case .medianoche: return "Cristal oscuro translúcido con luz especular"
        case .terminal: return "Fósforo CRT monoespaciado con líneas de barrido"
        case .system, .modernLight, .modernDark: return "Translúcido nativo de macOS"
        case .nord: return "Paleta oscura ártica · azul escarcha"
        case .catppuccinLatte: return "Paleta clara pastel · malva"
        case .catppuccinMocha: return "Paleta oscura cálida · malva"
        case .rosePine: return "Paleta oscura atmosférica · rosa ceniza"
        case .rosePineDawn: return "Paleta clara crema · rosa antiguo"
        case .tokyoNight: return "Paleta oscura índigo · azul neón"
        case .gruvboxLight: return "Paleta clara pergamino · óxido cálido"
        case .gruvboxDark: return "Paleta oscura retro · ámbar dorado"
        case .kanagawa: return "Paleta oscura sumi · ola índigo"
        case .everforest: return "Paleta oscura bosque · verde musgo"
        case .dracula: return "Paleta oscura nocturna · violeta"
        case .solarizedLight: return "Paleta clara cálida · azul cobalto"
        case .solarizedDark: return "Paleta oscura petróleo · cian"
        }
    }

    var searchAliases: [String] {
        switch self {
        case .papel: return ["editorial", "cuaderno", "serif", "paper", "washi"]
        case .estudio: return ["braun", "industrial", "rams", "dieter", "hardware", "teenage"]
        case .cianotipo: return ["blueprint", "plano", "tecnico", "arquitectura"]
        case .medianoche: return ["cristal", "glass", "obsidiana", "obsidian", "noche", "midnight"]
        case .rosePine, .rosePineDawn: return ["rose pine", "rosa"]
        case .catppuccinLatte, .catppuccinMocha: return ["catppuccin", "mocha", "latte"]
        case .gruvboxLight, .gruvboxDark: return ["gruvbox", "retro"]
        case .solarizedLight, .solarizedDark: return ["solarized"]
        default: return []
        }
    }

    /// Background & accent preview hexes for menu swatches.
    var swatchHexes: (bg: UInt32, accent: UInt32) {
        switch self {
        case .aqua: return (0xEFEFEF, 0x3A82DF)
        case .aquaGraphite: return (0xEFEFEF, 0x86909D)
        case .platinum: return (0xDDDDDD, 0xCCCCFF)
        case .archivo: return (0xFAFAF9, 0x28C6FF)
        case .archivoLight: return (0xFAFAF9, 0x111111)
        case .archivoDark: return (0x0E0E0E, 0xF2F2F2)
        case .papel: return (0xF6F1E7, 0xB53826)
        case .estudio: return (0xEAE8E3, 0xFF6A2A)
        case .cianotipo: return (0x102A47, 0xFFE082)
        case .medianoche: return (0x121520, 0x7B8FFF)
        case .terminal: return (0x0A0D0B, 0x39FF6A)
        case .system: return (0xD8D8DC, 0x006CE8)
        case .modernLight: return (0xF7F7F8, 0x006CE8)
        case .modernDark: return (0x222226, 0x006CE8)
        case .nord: return (0x2E3440, 0x88C0D0)
        case .catppuccinLatte: return (0xEFF1F5, 0x8839EF)
        case .catppuccinMocha: return (0x1E1E2E, 0xCBA6F7)
        case .rosePine: return (0x191724, 0xEBBCBA)
        case .rosePineDawn: return (0xFAF4ED, 0xA64B65)
        case .tokyoNight: return (0x1A1B26, 0x7AA2F7)
        case .gruvboxLight: return (0xFBF1C7, 0xAF3A03)
        case .gruvboxDark: return (0x282828, 0xFABD2F)
        case .kanagawa: return (0x1F1F28, 0x7E9CD8)
        case .everforest: return (0x2B3339, 0xA7C080)
        case .dracula: return (0x282A36, 0xBD93F9)
        case .solarizedLight: return (0xFDF6E3, 0x1B6CA8)
        case .solarizedDark: return (0x002B36, 0x2AA198)
        }
    }

    /// Light or dark depends on the system's appearance.
    var followsSystem: Bool { self == .system || self == .archivo }

    /// Whether the accent color setting changes this theme (supported by all themes).
    var usesAccent: Bool { true }

    /// Draws with the fonts in Resources/Fonts (registered lazily; worth prewarming at launch).
    var usesBundledFonts: Bool { self == .archivo || self == .archivoLight || self == .archivoDark }
}
