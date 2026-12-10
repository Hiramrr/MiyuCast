import AppKit

/// Builds the renderer for a theme setting.
enum ThemeFactory {
    static func make(_ id: ThemeID, accent: AccentChoice, systemIsDark: Bool) -> ThemeRenderer {
        switch id {
        case .aqua: return AquaRenderer(id: .aqua, gel: accent.color.map(AquaRenderer.Gel.tinted) ?? AquaRenderer.blue)
        case .aquaGraphite: return AquaRenderer(id: .aquaGraphite, gel: accent.color.map(AquaRenderer.Gel.tinted) ?? AquaRenderer.graphite)
        case .platinum: return PlatinumRenderer(accent: accent.color)
        case .archivo: return ArchivoRenderer(id: id, dark: systemIsDark, accent: accent.color)
        case .archivoLight: return ArchivoRenderer(id: id, dark: false, accent: accent.color)
        case .archivoDark: return ArchivoRenderer(id: id, dark: true, accent: accent.color)
        case .papel: return PapelRenderer(accent: accent.color)
        case .estudio: return EstudioRenderer(accent: accent.color)
        case .cianotipo: return CianotipoRenderer(accent: accent.color)
        case .medianoche: return MedianocheRenderer(accent: accent.color)
        case .terminal: return TerminalRenderer(phosphor: Palettes.phosphor(accent))
        case .system: return make(systemIsDark ? .modernDark : .modernLight, accent: accent, systemIsDark: systemIsDark)
        case .modernLight: return ModernRenderer(id: id, palette: Palettes.modernLight(accent: Palettes.accentColor(accent)), isDark: false, blur: .popover)
        case .modernDark: return ModernRenderer(id: id, palette: Palettes.modernDark(accent: Palettes.accentColor(accent)), isDark: true, blur: .popover)
        case .nord: return ModernRenderer(id: id, palette: Palettes.nord(accent: accent.color), isDark: true, blur: nil)
        case .catppuccinLatte: return ModernRenderer(id: id, palette: Palettes.catppuccinLatte(accent: accent.color), isDark: false, blur: nil)
        case .catppuccinMocha: return ModernRenderer(id: id, palette: Palettes.catppuccinMocha(accent: accent.color), isDark: true, blur: nil)
        case .rosePine: return ModernRenderer(id: id, palette: Palettes.rosePine(accent: accent.color), isDark: true, blur: nil)
        case .rosePineDawn: return ModernRenderer(id: id, palette: Palettes.rosePineDawn(accent: accent.color), isDark: false, blur: nil)
        case .tokyoNight: return ModernRenderer(id: id, palette: Palettes.tokyoNight(accent: accent.color), isDark: true, blur: nil)
        case .gruvboxLight: return ModernRenderer(id: id, palette: Palettes.gruvboxLight(accent: accent.color), isDark: false, blur: nil)
        case .gruvboxDark: return ModernRenderer(id: id, palette: Palettes.gruvboxDark(accent: accent.color), isDark: true, blur: nil)
        case .kanagawa: return ModernRenderer(id: id, palette: Palettes.kanagawa(accent: accent.color), isDark: true, blur: nil)
        case .everforest: return ModernRenderer(id: id, palette: Palettes.everforest(accent: accent.color), isDark: true, blur: nil)
        case .dracula: return ModernRenderer(id: id, palette: Palettes.dracula(accent: accent.color), isDark: true, blur: nil)
        case .solarizedLight: return ModernRenderer(id: id, palette: Palettes.solarizedLight(accent: accent.color), isDark: false, blur: nil)
        case .solarizedDark: return ModernRenderer(id: id, palette: Palettes.solarizedDark(accent: accent.color), isDark: true, blur: nil)
        }
    }
}
