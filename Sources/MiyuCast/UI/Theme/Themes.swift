import AppKit

/// The flat modern style, used by the light, dark and Nord themes.
final class ModernRenderer: ThemeRenderer {
    let blur: NSVisualEffectView.Material?

    init(id: ThemeID, palette: Palette, isDark: Bool, blur: NSVisualEffectView.Material?) {
        self.blur = blur
        super.init(id: id, palette: palette, isDark: isDark)
    }

    override var blurMaterial: NSVisualEffectView.Material? { blur }
    override var fieldEditNudge: CGFloat { 1 }
    override var placeholderNudge: CGFloat { 1 }
}

/// Builds the renderer for a theme setting.
enum Themes {
    static func make(_ id: ThemeID, accent: AccentChoice, systemIsDark: Bool) -> ThemeRenderer {
        switch id {
        case .aqua: return AquaRenderer(id: .aqua, gel: AquaRenderer.blue)
        case .aquaGraphite: return AquaRenderer(id: .aquaGraphite, gel: AquaRenderer.graphite)
        case .platinum: return PlatinumRenderer()
        case .system: return make(systemIsDark ? .modernDark : .modernLight, accent: accent, systemIsDark: systemIsDark)
        case .modernLight: return ModernRenderer(id: id, palette: modernLight(accent: accentColor(accent)), isDark: false, blur: .popover)
        case .modernDark: return ModernRenderer(id: id, palette: modernDark(accent: accentColor(accent)), isDark: true, blur: .popover)
        case .nord: return ModernRenderer(id: id, palette: nord(accent: accent.color), isDark: true, blur: nil)
        case .terminal: return TerminalRenderer(phosphor: phosphor(accent))
        case .archivo: return ArchivoRenderer(id: id, dark: systemIsDark)
        case .archivoLight: return ArchivoRenderer(id: id, dark: false)
        case .archivoDark: return ArchivoRenderer(id: id, dark: true)
        }
    }

    static func accentColor(_ a: AccentChoice) -> NSColor {
        a.color ?? NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor(hex: 0x0A7AFF)
    }

    /// Text that stays readable on top of `color` (dark text on yellow, white elsewhere).
    static func readable(on color: NSColor) -> (primary: NSColor, secondary: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? color
        let luminance = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return luminance > 0.62 ? (NSColor(white: 0.08, alpha: 1), NSColor(white: 0.08, alpha: 0.7))
                                : (.white, NSColor(white: 1, alpha: 0.8))
    }

    static func modernLight(accent: NSColor) -> Palette {
        let sel = readable(on: accent)
        return Palette(
            background: NSColor(white: 1, alpha: 0.72), solidBackground: NSColor(hex: 0xF7F7F8),
            text: NSColor(hex: 0x1D1D1F), secondaryText: NSColor(hex: 0x6E6E73), accent: accent,
            selectedText: sel.primary, selectedSecondaryText: sel.secondary, match: accent,
            separator: NSColor(white: 0, alpha: 0.09), placeholder: NSColor(hex: 0x98989D),
            border: NSColor(white: 0, alpha: 0.16), keycapFill: NSColor(white: 0, alpha: 0.07))
    }

    static func modernDark(accent: NSColor) -> Palette {
        let sel = readable(on: accent)
        let match = accent.blended(withFraction: 0.25, of: .white) ?? accent
        return Palette(
            background: NSColor(hex: 0x1E1E20, alpha: 0.78), solidBackground: NSColor(hex: 0x232326),
            text: NSColor(hex: 0xF2F2F7), secondaryText: NSColor(hex: 0x9C9CA3), accent: accent,
            selectedText: sel.primary, selectedSecondaryText: sel.secondary, match: match,
            separator: NSColor(white: 1, alpha: 0.09), placeholder: NSColor(hex: 0x6F6F76),
            border: NSColor(white: 1, alpha: 0.16), keycapFill: NSColor(white: 1, alpha: 0.09))
    }

    /// Arctic Ice Studio's Nord palette. Frost blue selection unless an accent is chosen.
    static func nord(accent: NSColor?) -> Palette {
        let frost = NSColor(hex: 0x88C0D0)
        let sel = accent ?? frost
        let text = readable(on: sel)
        return Palette(
            background: NSColor(hex: 0x2E3440), solidBackground: NSColor(hex: 0x2E3440),
            text: NSColor(hex: 0xECEFF4), secondaryText: NSColor(hex: 0x8F9BB3), accent: sel,
            selectedText: accent == nil ? NSColor(hex: 0x2E3440) : text.primary,
            selectedSecondaryText: accent == nil ? NSColor(hex: 0x3B4252) : text.secondary,
            match: accent ?? frost, separator: NSColor(hex: 0x3B4252), placeholder: NSColor(hex: 0x616E88),
            border: NSColor(hex: 0x4C566A), keycapFill: NSColor(hex: 0x3B4252))
    }

    /// Classic phosphors: green (default), amber for orange/yellow, otherwise the accent itself.
    static func phosphor(_ a: AccentChoice) -> NSColor {
        switch a {
        case .system, .green: return NSColor(hex: 0x39FF6A)
        case .orange, .yellow: return NSColor(hex: 0xFFB000)
        case .graphite: return NSColor(hex: 0xD8D8D8)
        default: return (a.color ?? .green).blended(withFraction: 0.3, of: .white)!
        }
    }
}
