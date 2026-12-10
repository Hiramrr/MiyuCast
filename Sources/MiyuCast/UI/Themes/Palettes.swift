import AppKit

/// Colors of the palette-driven themes (modern light/dark, Nord, Catppuccin, Rosé Pine, Tokyo Night,
/// Gruvbox, Kanagawa, Everforest, Dracula, Solarized), the Terminal phosphor, and WCAG contrast helpers.
enum Palettes {
    static func accentColor(_ a: AccentChoice) -> NSColor {
        a.color ?? NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor(hex: 0x006CE8)
    }

    // MARK: - WCAG 2.1 contrast helpers

    /// Composites `fg` (potentially translucent) over opaque `bg` in sRGB.
    static func composite(_ fg: NSColor, over bg: NSColor) -> NSColor {
        let f = fg.usingColorSpace(.sRGB) ?? fg
        let b = bg.usingColorSpace(.sRGB) ?? bg
        let a = f.alphaComponent
        guard a < 1 else { return f }
        return NSColor(srgbRed: f.redComponent * a + b.redComponent * (1 - a),
                       green: f.greenComponent * a + b.greenComponent * (1 - a),
                       blue: f.blueComponent * a + b.blueComponent * (1 - a), alpha: 1)
    }

    /// Relative luminance per WCAG 2.1 (sRGB linearized).
    static func relativeLuminance(_ color: NSColor) -> CGFloat {
        let c = color.usingColorSpace(.sRGB) ?? color
        func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }

    /// WCAG contrast ratio (1.0…21.0) of `foreground` drawn on top of `background`.
    static func contrastRatio(_ foreground: NSColor, on background: NSColor) -> CGFloat {
        let fg = composite(foreground, over: background)
        let l1 = relativeLuminance(fg)
        let l2 = relativeLuminance(background)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// Text that stays readable on top of `color`: picks whichever of dark ink or light ink has
    /// higher WCAG contrast, and selects a secondary alpha that still keeps >= 4.5:1 where possible.
    static func readable(on color: NSColor,
                         darkInk: NSColor = NSColor(hex: 0x111114),
                         lightInk: NSColor = .white) -> (primary: NSColor, secondary: NSColor) {
        let bg = color.usingColorSpace(.sRGB) ?? color
        let darkR = contrastRatio(darkInk, on: bg)
        let lightR = contrastRatio(lightInk, on: bg)
        let primary = darkR >= lightR ? darkInk : lightInk
        var secondary = primary
        for step in 0...5 {
            let alpha = CGFloat(0.80) + CGFloat(step) * 0.04
            let candidate = primary.withAlphaComponent(alpha)
            if contrastRatio(candidate, on: bg) >= 4.5 {
                secondary = candidate
                break
            }
        }
        return (primary, secondary)
    }

    /// Shifts `color` toward light (on dark backgrounds) or dark (on light backgrounds) only as far
    /// as needed to reach `minRatio` contrast on `background`, keeping the hue recognizable.
    static func contrastingMatch(_ color: NSColor, on background: NSColor, minRatio: CGFloat = 4.6) -> NSColor {
        let c = color.usingColorSpace(.sRGB) ?? color
        let bg = background.usingColorSpace(.sRGB) ?? background
        if contrastRatio(c, on: bg) >= minRatio { return c }
        let target: NSColor = relativeLuminance(bg) < 0.25 ? .white : NSColor(hex: 0x101012)
        for step in 1...16 {
            let candidate = c.blended(withFraction: CGFloat(step) / 16.0, of: target) ?? c
            if contrastRatio(candidate, on: bg) >= minRatio { return candidate }
        }
        return target
    }

    // MARK: - Modern translucent themes

    static func modernLight(accent: NSColor) -> Palette {
        let solid = NSColor(hex: 0xF7F7F8)
        let sel = readable(on: accent)
        let match = contrastingMatch(accent, on: solid, minRatio: 4.6)
        return Palette(
            background: NSColor(white: 1, alpha: 0.78), solidBackground: solid,
            text: NSColor(hex: 0x1D1D1F), secondaryText: NSColor(hex: 0x5C5C62), accent: accent,
            selectedText: sel.primary, selectedSecondaryText: sel.secondary, match: match,
            separator: NSColor(white: 0, alpha: 0.10), placeholder: NSColor(hex: 0x76767D),
            border: NSColor(white: 0, alpha: 0.16), keycapFill: NSColor(white: 0, alpha: 0.07))
    }

    static func modernDark(accent: NSColor) -> Palette {
        let solid = NSColor(hex: 0x222226)
        let sel = readable(on: accent)
        let match = contrastingMatch(accent, on: solid, minRatio: 4.8)
        return Palette(
            background: NSColor(hex: 0x1E1E21, alpha: 0.80), solidBackground: solid,
            text: NSColor(hex: 0xF2F2F7), secondaryText: NSColor(hex: 0xA4A4AD), accent: accent,
            selectedText: sel.primary, selectedSecondaryText: sel.secondary, match: match,
            separator: NSColor(white: 1, alpha: 0.10), placeholder: NSColor(hex: 0x7E7E87),
            border: NSColor(white: 1, alpha: 0.16), keycapFill: NSColor(white: 1, alpha: 0.09))
    }

    // MARK: - Curated opaque palettes

    /// Builds a curated palette with optional user accent override and guaranteed contrast on both
    /// the selected row and highlighted fuzzy-match letters.
    private static func curated(
        bg: UInt32,
        text: UInt32,
        secondary: UInt32,
        defaultAccent: UInt32,
        defaultSelectedText: UInt32,
        defaultSelectedSecondary: UInt32,
        defaultMatch: UInt32? = nil,
        separator: UInt32,
        placeholder: UInt32,
        border: UInt32,
        keycapFill: UInt32,
        accentOverride: NSColor?
    ) -> Palette {
        let bgColor = NSColor(hex: bg)
        let sel = accentOverride ?? NSColor(hex: defaultAccent)
        let selText: NSColor
        let selSec: NSColor
        let matchColor: NSColor
        if let custom = accentOverride {
            let ink = readable(on: custom)
            selText = ink.primary
            selSec = ink.secondary
            matchColor = contrastingMatch(custom, on: bgColor, minRatio: 4.6)
        } else {
            selText = NSColor(hex: defaultSelectedText)
            selSec = NSColor(hex: defaultSelectedSecondary)
            matchColor = contrastingMatch(NSColor(hex: defaultMatch ?? defaultAccent), on: bgColor, minRatio: 4.6)
        }
        return Palette(
            background: bgColor, solidBackground: bgColor,
            text: NSColor(hex: text), secondaryText: NSColor(hex: secondary),
            accent: sel, selectedText: selText, selectedSecondaryText: selSec,
            match: matchColor, separator: NSColor(hex: separator),
            placeholder: NSColor(hex: placeholder), border: NSColor(hex: border),
            keycapFill: NSColor(hex: keycapFill)
        )
    }

    /// Arctic Ice Studio's Nord palette. Frost blue selection unless an accent is chosen.
    static func nord(accent: NSColor?) -> Palette {
        curated(bg: 0x2E3440, text: 0xECEFF4, secondary: 0xA0ACC2,
                defaultAccent: 0x88C0D0, defaultSelectedText: 0x1D222B, defaultSelectedSecondary: 0x2E3440,
                separator: 0x3B4252, placeholder: 0x7D8BA5, border: 0x4C566A, keycapFill: 0x3B4252,
                accentOverride: accent)
    }

    /// Catppuccin Latte (soothing pastel light). Mauve accent by default.
    static func catppuccinLatte(accent: NSColor?) -> Palette {
        curated(bg: 0xEFF1F5, text: 0x4C4F69, secondary: 0x5C5F77,
                defaultAccent: 0x8839EF, defaultSelectedText: 0xFFFFFF, defaultSelectedSecondary: 0xF2EAFF,
                defaultMatch: 0x792EE0, separator: 0xCCD0DA, placeholder: 0x6C6F85,
                border: 0xBCC0CC, keycapFill: 0xDCE0E8, accentOverride: accent)
    }

    /// Catppuccin Mocha (soothing pastel dark). Soft mauve selection by default.
    static func catppuccinMocha(accent: NSColor?) -> Palette {
        curated(bg: 0x1E1E2E, text: 0xCDD6F4, secondary: 0xA6ADC8,
                defaultAccent: 0xCBA6F7, defaultSelectedText: 0x11111B, defaultSelectedSecondary: 0x241F36,
                separator: 0x313244, placeholder: 0x7F849C, border: 0x45475A, keycapFill: 0x313244,
                accentOverride: accent)
    }

    /// Rosé Pine (dark atmospheric Soho palette). Rose selection by default.
    static func rosePine(accent: NSColor?) -> Palette {
        curated(bg: 0x191724, text: 0xE0DEF4, secondary: 0xA7A3BE,
                defaultAccent: 0xEBBCBA, defaultSelectedText: 0x191724, defaultSelectedSecondary: 0x332934,
                separator: 0x2A273F, placeholder: 0x7E7999, border: 0x403D52, keycapFill: 0x26233A,
                accentOverride: accent)
    }

    /// Rosé Pine Dawn (warm sunlit parchment-rose light palette). Deep rose selection by default.
    static func rosePineDawn(accent: NSColor?) -> Palette {
        curated(bg: 0xFAF4ED, text: 0x4E496E, secondary: 0x65607F,
                defaultAccent: 0xA64B65, defaultSelectedText: 0xFFFFFF, defaultSelectedSecondary: 0xFFF3F6,
                defaultMatch: 0x9C405B, separator: 0xDFDAD9, placeholder: 0x7A7491,
                border: 0xCECACD, keycapFill: 0xEAE1D7, accentOverride: accent)
    }

    /// Tokyo Night (crisp electric indigo night). Bright sky-blue selection by default.
    static func tokyoNight(accent: NSColor?) -> Palette {
        curated(bg: 0x1A1B26, text: 0xC8D3F5, secondary: 0x8E99C7,
                defaultAccent: 0x7AA2F7, defaultSelectedText: 0x131520, defaultSelectedSecondary: 0x1D253B,
                separator: 0x292E42, placeholder: 0x6B75A1, border: 0x3B4261, keycapFill: 0x292E42,
                accentOverride: accent)
    }

    /// Gruvbox Light (warm vintage parchment). Burnt rust accent by default.
    static func gruvboxLight(accent: NSColor?) -> Palette {
        curated(bg: 0xFBF1C7, text: 0x282828, secondary: 0x5A524C,
                defaultAccent: 0xAF3A03, defaultSelectedText: 0xFBF1C7, defaultSelectedSecondary: 0xF5E1B3,
                separator: 0xD5C4A1, placeholder: 0x73695F, border: 0xBDAE93, keycapFill: 0xEBDBB2,
                accentOverride: accent)
    }

    /// Gruvbox Dark (retro warm earth). Golden amber accent by default.
    static func gruvboxDark(accent: NSColor?) -> Palette {
        curated(bg: 0x282828, text: 0xEBDBB2, secondary: 0xBDAE93,
                defaultAccent: 0xFABD2F, defaultSelectedText: 0x1D2021, defaultSelectedSecondary: 0x362C17,
                separator: 0x3C3836, placeholder: 0x928374, border: 0x504945, keycapFill: 0x3C3836,
                accentOverride: accent)
    }

    /// Kanagawa (inspired by Hokusai's Great Wave). Crystal wave-blue selection by default.
    static func kanagawa(accent: NSColor?) -> Palette {
        curated(bg: 0x1F1F28, text: 0xDCD7BA, secondary: 0xA8A699,
                defaultAccent: 0x7E9CD8, defaultSelectedText: 0x14141B, defaultSelectedSecondary: 0x1E2536,
                separator: 0x2A2A37, placeholder: 0x7F7E78, border: 0x363646, keycapFill: 0x2A2A37,
                accentOverride: accent)
    }

    /// Everforest Dark (restful muted forest sage). Moss green accent by default.
    static func everforest(accent: NSColor?) -> Palette {
        curated(bg: 0x2B3339, text: 0xD3C6AA, secondary: 0xA7B3A2,
                defaultAccent: 0xA7C080, defaultSelectedText: 0x1B211E, defaultSelectedSecondary: 0x29332A,
                separator: 0x374145, placeholder: 0x829181, border: 0x495156, keycapFill: 0x374145,
                accentOverride: accent)
    }

    /// Dracula (high-contrast nocturnal violet). Signature purple selection by default.
    static func dracula(accent: NSColor?) -> Palette {
        curated(bg: 0x282A36, text: 0xF8F8F2, secondary: 0xA8B2D1,
                defaultAccent: 0xBD93F9, defaultSelectedText: 0x1B1C24, defaultSelectedSecondary: 0x2B2542,
                separator: 0x3A3D4E, placeholder: 0x828CB0, border: 0x4D526A, keycapFill: 0x383B4C,
                accentOverride: accent)
    }

    /// Solarized Light (warm precision base3). Cobalt blue accent tuned for AA contrast.
    static func solarizedLight(accent: NSColor?) -> Palette {
        curated(bg: 0xFDF6E3, text: 0x073642, secondary: 0x4E646B,
                defaultAccent: 0x1B6CA8, defaultSelectedText: 0xFFFFFF, defaultSelectedSecondary: 0xEDF6FC,
                defaultMatch: 0x17629B, separator: 0xDDD6C1, placeholder: 0x697D82,
                border: 0xC9C1AB, keycapFill: 0xEEE8D5, accentOverride: accent)
    }

    /// Solarized Dark (precision deep teal base03). Signature cyan selection by default.
    static func solarizedDark(accent: NSColor?) -> Palette {
        curated(bg: 0x002B36, text: 0xEEE8D5, secondary: 0x99A8A8,
                defaultAccent: 0x2AA198, defaultSelectedText: 0x001E26, defaultSelectedSecondary: 0x052C33,
                defaultMatch: 0x35B5AC, separator: 0x0A3C49, placeholder: 0x738A90,
                border: 0x164E5C, keycapFill: 0x073642, accentOverride: accent)
    }

    // MARK: - Terminal phosphor

    /// Classic phosphors: green (default), amber for orange/yellow, otherwise a bright tint of the accent.
    static func phosphor(_ a: AccentChoice) -> NSColor {
        switch a {
        case .system, .green: return NSColor(hex: 0x39FF6A)
        case .orange, .yellow: return NSColor(hex: 0xFFB000)
        case .graphite: return NSColor(hex: 0xD8D8D8)
        default: return contrastingMatch((a.color ?? .green).blended(withFraction: 0.35, of: .white)!, on: TerminalRenderer.screen, minRatio: 6.5)
        }
    }
}
