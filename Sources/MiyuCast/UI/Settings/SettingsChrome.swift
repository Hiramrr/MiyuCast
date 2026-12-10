import AppKit
import MiyuCore

/// Theme-adapted drawing primitives for the high-density Settings window.
/// Reads the active `ThemeRenderer` and tailors chrome, buttons, checkboxes, radios, LEDs,
/// inset tables, and dividers to look authentic in every single MiyuCast theme.
enum SettingsChrome {
    enum Style {
        case aqua(graphite: Bool)
        case platinum
        case archivo(dark: Bool)
        case papel
        case estudio
        case cianotipo
        case medianoche
        case terminal
        case flat
    }

    static func style(for theme: ThemeRenderer) -> Style {
        switch theme.id {
        case .aqua: return .aqua(graphite: false)
        case .aquaGraphite: return .aqua(graphite: true)
        case .platinum: return .platinum
        case .archivo, .archivoLight, .archivoDark: return .archivo(dark: theme.isDark)
        case .papel: return .papel
        case .estudio: return .estudio
        case .cianotipo: return .cianotipo
        case .medianoche: return .medianoche
        case .terminal: return .terminal
        default: return .flat
        }
    }

    // MARK: - Derived surface colors

    static func insetSurface(for theme: ThemeRenderer) -> NSColor {
        switch style(for: theme) {
        case .aqua, .platinum:
            return .white
        case .papel:
            return NSColor(hex: 0xFBF8F1)
        case .estudio:
            return NSColor(hex: 0xF5F3EE)
        case .cianotipo:
            return NSColor(hex: 0x0B213A, alpha: 0.72)
        case .medianoche:
            return NSColor(hex: 0x161A28, alpha: 0.78)
        case .terminal:
            return NSColor(hex: 0x070A08)
        case .archivo(let dark):
            return dark ? NSColor(hex: 0x161616) : .white
        case .flat:
            if theme.isDark {
                return theme.palette.solidBackground.blended(withFraction: 0.08, of: .black) ?? theme.palette.solidBackground
            }
            return theme.palette.solidBackground.blended(withFraction: 0.55, of: .white) ?? .white
        }
    }

    static func headerSurface(for theme: ThemeRenderer) -> NSColor {
        switch style(for: theme) {
        case .aqua:
            return NSColor(hex: 0xE2E2E2)
        case .platinum:
            return PlatinumRenderer.face
        case .papel:
            return NSColor(hex: 0xEFE8DA)
        case .estudio:
            return NSColor(hex: 0xE2DFD9)
        case .cianotipo:
            return NSColor(hex: 0x0C223B)
        case .medianoche:
            return NSColor(hex: 0x1A1F30, alpha: 0.85)
        case .terminal:
            return NSColor(hex: 0x121814)
        case .archivo(let dark):
            return dark ? NSColor(hex: 0x181818) : NSColor(hex: 0xF1F1EF)
        case .flat:
            return theme.isDark
                ? theme.palette.solidBackground.blended(withFraction: 0.08, of: .white) ?? theme.palette.solidBackground
                : theme.palette.solidBackground.blended(withFraction: 0.05, of: .black) ?? theme.palette.solidBackground
        }
    }

    static func controlBorder(for theme: ThemeRenderer) -> NSColor {
        switch style(for: theme) {
        case .aqua: return NSColor(hex: 0x8F8F8F)
        case .platinum: return PlatinumRenderer.darkEdge
        case .papel: return NSColor(hex: 0xC2B49E)
        case .estudio: return NSColor(hex: 0xB0ABA2)
        case .cianotipo: return NSColor(hex: 0x6AA2D6, alpha: 0.55)
        case .medianoche: return NSColor(white: 1, alpha: 0.16)
        case .terminal: return theme.palette.accent.withAlphaComponent(0.55)
        case .archivo(let dark): return dark ? NSColor(white: 1, alpha: 0.22) : NSColor(white: 0, alpha: 0.22)
        case .flat: return theme.palette.border
        }
    }

    static func rowStripe(for theme: ThemeRenderer) -> NSColor {
        switch style(for: theme) {
        case .aqua: return Aqua.rowStripe
        case .platinum: return NSColor(hex: 0xF6F6F6)
        case .papel: return NSColor(hex: 0xF5EFE3)
        case .estudio: return NSColor(hex: 0xEFECE6)
        case .cianotipo: return NSColor(white: 1, alpha: 0.03)
        case .medianoche: return NSColor(white: 1, alpha: 0.025)
        case .terminal: return theme.palette.accent.withAlphaComponent(0.04)
        case .archivo(let dark): return dark ? NSColor(white: 1, alpha: 0.03) : NSColor(white: 0, alpha: 0.025)
        case .flat: return theme.isDark ? NSColor(white: 1, alpha: 0.028) : NSColor(white: 0, alpha: 0.024)
        }
    }

    static func accentFill(for theme: ThemeRenderer) -> NSColor {
        if let aqua = theme as? AquaRenderer { return aqua.gel.highlight }
        if let estudio = theme as? EstudioRenderer { return estudio.ledColor }
        if let papel = theme as? PapelRenderer { return papel.accentInk }
        if let ciano = theme as? CianotipoRenderer { return ciano.pencilAccent }
        if let plat = theme as? PlatinumRenderer { return plat.highlightFill }
        return theme.palette.accent
    }

    private static func aquaGel(for theme: ThemeRenderer, graphite: Bool) -> AquaRenderer.Gel {
        (theme as? AquaRenderer)?.gel ?? (graphite ? AquaRenderer.graphite : AquaRenderer.blue)
    }

    static func controlCornerRadius(for theme: ThemeRenderer) -> CGFloat {
        switch style(for: theme) {
        case .platinum: return 0
        case .cianotipo, .terminal: return 2.5
        case .estudio: return 4
        default: return 4.5
        }
    }

    // MARK: - Window Chrome

    private static let aquaToolbarGrad = Aqua.gradient([(0xE9E9E9, 0), (0xD6D6D6, 0.5), (0xC5C5C5, 1)])
    private static let aquaSubtleBtnGrad = Aqua.gradient([(0xFFFFFF, 0), (0xF2F2F2, 0.48), (0xE0E0E0, 0.52), (0xEBEBEB, 1)])
    private static let aquaPressedBtnGrad = Aqua.gradient([(0xD0D0D0, 0), (0xDFDFDF, 1)])
    private static let aquaTableHeaderGrad = Aqua.gradient([(0xFCFCFC, 0), (0xEBEBEB, 0.5), (0xDFDFDF, 0.52), (0xECECEC, 1)])
    private static let aquaCheckboxOffGrad = Aqua.gradient([(0xE8E8E8, 0), (0xFFFFFF, 0.45), (0xF5F5F5, 1)])
    private static let estudioBtnGrad = Aqua.gradient([(0xF7F6F2, 0), (0xE5E2DB, 1)])
    private static let estudioBtnPressedGrad = Aqua.gradient([(0xDCD8CF, 0), (0xE9E6DF, 1)])

    /// Draws the unified title + toolbar chrome at the top of the Settings window.
    static func drawToolbarChrome(_ rect: NSRect, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua:
            aquaToolbarGrad.draw(in: rect, angle: 90)
            NSColor(white: 1, alpha: 0.78).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
            NSColor(hex: 0x7E7E7E).setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .platinum:
            let titleH: CGFloat = 22
            let titleR = NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: titleH)
            let toolR = NSRect(x: rect.minX, y: rect.minY + titleH, width: rect.width, height: rect.height - titleH)
            PlatinumRenderer.face.setFill(); titleR.fill()
            PlatinumRenderer.bevel(titleR, raised: true)
            for i in 0..<6 {
                let y = titleR.minY + 5 + CGFloat(i) * 2
                (i % 2 == 0 ? NSColor.white : PlatinumRenderer.shadowEdge).setFill()
                NSRect(x: titleR.minX + 6, y: y, width: titleR.width - 12, height: 1).fill()
            }
            PlatinumRenderer.darkEdge.setFill()
            NSRect(x: titleR.minX, y: titleR.maxY - 1, width: titleR.width, height: 1).fill()
            PlatinumRenderer.face.setFill(); toolR.fill()
            PlatinumRenderer.bevel(toolR, raised: true)
            PlatinumRenderer.darkEdge.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .estudio:
            Aqua.gradient([(0xECEAE5, 0), (0xDFDCD5, 1)]).draw(in: rect, angle: 90)
            NSColor(white: 1, alpha: 0.7).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .papel:
            NSColor(hex: 0xEFE8DA).setFill()
            rect.fill()
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .cianotipo:
            NSColor(hex: 0x0C223B).setFill()
            rect.fill()
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .terminal:
            Aqua.gradient([(0x343434, 0), (0x202020, 1)]).draw(in: rect, angle: 90)
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .archivo:
            headerSurface(for: theme).setFill()
            rect.fill()
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .medianoche:
            NSColor(hex: 0x161A28, alpha: 0.75).setFill()
            rect.fill()
            NSColor(white: 1, alpha: 0.12).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        case .flat:
            if theme.usesBlur {
                (theme.isDark ? NSColor(white: 1, alpha: 0.04) : NSColor(white: 0, alpha: 0.035)).setFill()
            } else {
                headerSurface(for: theme).setFill()
            }
            rect.fill()
            theme.palette.separator.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
        }
    }

    /// Draws the top identity strip background (slightly tinted under the toolbar).
    static func drawIdentityBand(_ rect: NSRect, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua:
            Aqua.pinstripes(rect)
            NSColor(white: 1, alpha: 0.16).setFill()
            rect.fill()
        case .platinum:
            PlatinumRenderer.face.setFill()
            rect.fill()
        case .terminal, .cianotipo, .papel, .archivo, .estudio:
            theme.drawBody(rect)
        case .medianoche, .flat:
            theme.drawBody(rect)
        }
        drawEtchedDivider(y: rect.maxY - 2, x: rect.minX, width: rect.width, theme: theme)
    }

    /// Draws the bottom lock/help bar.
    static func drawBottomBar(_ rect: NSRect, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua:
            Aqua.footerMetal.draw(in: rect, angle: 90)
            NSColor(hex: 0x8E8E8E).setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
            NSColor(white: 1, alpha: 0.72).setFill()
            NSRect(x: rect.minX, y: rect.minY + 1, width: rect.width, height: 1).fill()
        case .platinum:
            PlatinumRenderer.face.setFill(); rect.fill()
            PlatinumRenderer.darkEdge.setFill()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1).fill()
            NSColor.white.setFill()
            NSRect(x: rect.minX, y: rect.minY + 1, width: rect.width, height: 1).fill()
        default:
            theme.drawFooter(rect)
        }
    }

    /// Draws an etched horizontal divider (classic 2px groove in light/classic themes, 1px hairline elsewhere).
    static func drawEtchedDivider(y: CGFloat, x: CGFloat, width: CGFloat, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua:
            NSColor(hex: 0xB8B8B8).setFill()
            NSRect(x: x, y: y, width: width, height: 1).fill()
            NSColor(white: 1, alpha: 0.75).setFill()
            NSRect(x: x, y: y + 1, width: width, height: 1).fill()
        case .platinum:
            PlatinumRenderer.shadowEdge.setFill()
            NSRect(x: x, y: y, width: width, height: 1).fill()
            NSColor.white.setFill()
            NSRect(x: x, y: y + 1, width: width, height: 1).fill()
        case .estudio:
            theme.palette.separator.setFill()
            NSRect(x: x, y: y, width: width, height: 1).fill()
            NSColor(white: 1, alpha: 0.65).setFill()
            NSRect(x: x, y: y + 1, width: width, height: 1).fill()
        default:
            theme.palette.separator.setFill()
            NSRect(x: x, y: y, width: width, height: 1).fill()
        }
    }

    // MARK: - Window Close / Minimize Controls

    static func drawTrafficLight(in rect: NSRect, kind: Int, hovered: Bool, theme: ThemeRenderer) {
        // kind: 0 = close, 1 = minimize, 2 = zoom (decorative)
        switch style(for: theme) {
        case .aqua(let graphite):
            let orbColor: OrbColor
            if graphite {
                orbColor = .graphite
            } else {
                orbColor = kind == 0 ? .red : (kind == 1 ? .yellow : .green)
            }
            Aqua.orb(rect, orbColor, glow: false)
            if hovered {
                let sym = kind == 0 ? "xmark" : (kind == 1 ? "minus" : "plus")
                SymbolImage.draw(sym, pointSize: 7, color: NSColor(white: 0.1, alpha: 0.75), weight: .bold,
                                 at: NSPoint(x: rect.midX, y: rect.midY))
            }
        case .platinum:
            guard kind == 0 else { return }
            PlatinumRenderer.face.setFill()
            rect.insetBy(dx: -1, dy: 0).fill()
            PlatinumRenderer.bevel(rect, raised: false)
            PlatinumRenderer.bevel(rect.insetBy(dx: 1, dy: 1), raised: true)
            if hovered {
                NSColor.black.withAlphaComponent(0.35).setFill()
                rect.insetBy(dx: 3, dy: 3).fill()
            }
        default:
            let fill: NSColor
            if kind == 0 {
                fill = hovered ? NSColor(hex: 0xFF5F57) : NSColor(hex: 0xFF5F57, alpha: theme.isDark ? 0.85 : 0.9)
            } else if kind == 1 {
                fill = hovered ? NSColor(hex: 0xFEBC2E) : NSColor(hex: 0xFEBC2E, alpha: theme.isDark ? 0.85 : 0.9)
            } else {
                fill = theme.palette.separator
            }
            fill.setFill()
            NSBezierPath(ovalIn: rect).fill()
            NSColor(white: theme.isDark ? 1 : 0, alpha: 0.18).setStroke()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 0.4, dy: 0.4))
            ring.lineWidth = 0.7
            ring.stroke()
            if hovered && kind < 2 {
                let sym = kind == 0 ? "xmark" : "minus"
                SymbolImage.draw(sym, pointSize: 7, color: NSColor(white: 0.1, alpha: 0.8), weight: .bold,
                                 at: NSPoint(x: rect.midX, y: rect.midY))
            }
        }
    }

    // MARK: - Buttons

    static func drawButton(_ rect: NSRect, title: String? = nil, symbol: String? = nil,
                           pressed: Bool, hovered: Bool, enabled: Bool, primary: Bool = false,
                           radius overrideRadius: CGFloat? = nil, theme: ThemeRenderer) {
        let alpha: CGFloat = enabled ? 1.0 : 0.48
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        defer { NSGraphicsContext.restoreGraphicsState() }

        let rad = overrideRadius ?? controlCornerRadius(for: theme)
        let box = rect.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: box, xRadius: rad, yRadius: rad)

        switch style(for: theme) {
        case .aqua(let graphite):
            if primary {
                let gel = aquaGel(for: theme, graphite: graphite)
                if rad == 0 {
                    gel.main.draw(in: rect, angle: 90)
                } else {
                    Aqua.gel(rect, radius: min(rad, rect.height / 2), gradient: gel.main, border: gel.border)
                }
            } else {
                (pressed ? aquaPressedBtnGrad : aquaSubtleBtnGrad).draw(in: path, angle: 90)
                NSColor(hex: pressed ? 0x6F6F6F : 0x8F8F8F).setStroke()
                path.lineWidth = 1
                path.stroke()
                if !pressed {
                    NSColor(white: 1, alpha: 0.8).setFill()
                    NSRect(x: box.minX + rad, y: box.minY + 1, width: max(0, box.width - rad * 2), height: 1).fill()
                }
            }
        case .platinum:
            if primary {
                ((theme as? PlatinumRenderer)?.highlightFill ?? PlatinumRenderer.lavender).setFill()
                rect.fill()
                PlatinumRenderer.bevel(rect, raised: false)
                NSColor(hex: 0x222222).setStroke()
                NSBezierPath(rect: box).stroke()
            } else {
                PlatinumRenderer.drawButton(rect, pressed: pressed)
            }
        case .archivo(let dark):
            if primary {
                if rad == 0 {
                    theme.palette.accent.setFill()
                    rect.fill()
                } else {
                    Candy.pill(rect, active: !dark)
                }
            } else {
                (pressed ? theme.palette.separator : insetSurface(for: theme)).setFill()
                path.fill()
                controlBorder(for: theme).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        case .papel:
            if primary {
                ((theme as? PapelRenderer)?.accentInk ?? NSColor(hex: 0xB53826)).setFill()
                path.fill()
            } else {
                if !pressed && rad > 0 {
                    NSColor(hex: 0xDDD3C1).setFill()
                    NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 1), xRadius: rad, yRadius: rad).fill()
                }
                (pressed ? NSColor(hex: 0xE7DEC9) : NSColor(hex: 0xFBF8F1)).setFill()
                path.fill()
                controlBorder(for: theme).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        case .estudio:
            if primary {
                NSColor(hex: 0x222427).setFill()
                path.fill()
            } else {
                if !pressed && rad > 0 {
                    NSColor(hex: 0xC6C1B8).setFill()
                    NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 1), xRadius: rad, yRadius: rad).fill()
                }
                (pressed ? estudioBtnPressedGrad : estudioBtnGrad).draw(in: path, angle: 90)
                controlBorder(for: theme).setStroke()
                path.lineWidth = 0.9
                path.stroke()
            }
        case .cianotipo:
            if primary {
                ((theme as? CianotipoRenderer)?.selectionPaper ?? NSColor(hex: 0xE8F3FF)).setFill()
                path.fill()
            } else {
                (pressed ? NSColor(hex: 0x244C7A) : NSColor(hex: 0x1A3B60)).setFill()
                path.fill()
                NSColor(hex: 0xA4C7E8, alpha: hovered ? 0.9 : 0.6).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        case .medianoche:
            if primary {
                let fill = NSColor(hex: 0x1E2336).blended(withFraction: 0.36, of: theme.palette.accent) ?? theme.palette.accent
                fill.setFill()
                path.fill()
                theme.palette.accent.withAlphaComponent(0.65).setStroke()
                path.lineWidth = 0.9
                path.stroke()
            } else {
                (pressed ? NSColor(white: 1, alpha: 0.14) : (hovered ? NSColor(white: 1, alpha: 0.10) : NSColor(white: 1, alpha: 0.06))).setFill()
                path.fill()
                NSColor(white: 1, alpha: hovered ? 0.28 : 0.16).setStroke()
                path.lineWidth = 0.9
                path.stroke()
            }
        case .terminal:
            if primary || pressed {
                theme.palette.accent.setFill()
                path.fill()
            } else {
                NSColor(hex: 0x111713).setFill()
                path.fill()
                theme.palette.accent.withAlphaComponent(hovered ? 0.95 : 0.55).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
        case .flat:
            if primary {
                theme.palette.accent.withAlphaComponent(pressed ? 0.85 : 1.0).setFill()
                path.fill()
            } else {
                let fill: NSColor
                if theme.isDark {
                    fill = NSColor(white: 1, alpha: pressed ? 0.16 : (hovered ? 0.12 : 0.08))
                } else {
                    fill = pressed ? NSColor(white: 0, alpha: 0.10) : (hovered ? NSColor(white: 1, alpha: 0.95) : NSColor(white: 1, alpha: 0.82))
                }
                fill.setFill()
                path.fill()
                controlBorder(for: theme).setStroke()
                path.lineWidth = 0.9
                path.stroke()
            }
        }

        let fg: NSColor
        if primary {
            switch style(for: theme) {
            case .papel:
                fg = Palettes.readable(on: (theme as? PapelRenderer)?.accentInk ?? NSColor(hex: 0xB53826)).primary
            case .archivo:
                fg = rad == 0 ? Palettes.readable(on: theme.palette.accent).primary : theme.palette.selectedText
            default:
                fg = theme.palette.selectedText
            }
        } else if case .terminal = style(for: theme), pressed {
            fg = TerminalRenderer.screen
        } else {
            fg = theme.palette.text
        }

        if let symbol {
            SymbolImage.draw(symbol, pointSize: min(11, rect.height * 0.52), color: fg, weight: .semibold,
                             at: NSPoint(x: rect.midX, y: rect.midY))
        } else if let title {
            let font = theme.font(11.5, bold: primary)
            var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
            if case .aqua = style(for: theme), !primary {
                attrs[.shadow] = Aqua.defaultEngraved
            }
            ThemeRenderer.drawOptical(title, in: rect, attributes: attrs)
        }
    }

    // MARK: - Checkbox & Radio

    static func drawCheckbox(_ rect: NSRect, checked: Bool, enabled: Bool, onSelectedRow: Bool = false, theme: ThemeRenderer) {
        let alpha: CGFloat = enabled ? 1.0 : 0.45
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        defer { NSGraphicsContext.restoreGraphicsState() }

        let box = rect.insetBy(dx: 0.5, dy: 0.5)
        let rad: CGFloat
        switch style(for: theme) {
        case .platinum: rad = 0
        case .cianotipo, .terminal: rad = 2
        default: rad = 3
        }
        let path = NSBezierPath(roundedRect: box, xRadius: rad, yRadius: rad)

        switch style(for: theme) {
        case .aqua(let graphite):
            let gel = aquaGel(for: theme, graphite: graphite)
            if checked {
                gel.main.draw(in: path, angle: 90)
                gel.border.setStroke()
                path.lineWidth = 1
                path.stroke()
            } else {
                aquaCheckboxOffGrad.draw(in: path, angle: 90)
                NSColor(hex: onSelectedRow ? 0x204885 : 0x7A7A7A).setStroke()
                path.lineWidth = 1
                path.stroke()
            }
            if checked {
                drawCheckmark(in: rect, color: gel.selectedText, lineWidth: 1.9)
            }
        case .platinum:
            NSColor.white.setFill()
            path.fill()
            PlatinumRenderer.bevel(rect, raised: false)
            NSColor.black.setStroke()
            path.lineWidth = 1
            path.stroke()
            if checked {
                drawCheckmark(in: rect, color: .black, lineWidth: 1.8)
            }
        case .terminal:
            let fg = onSelectedRow ? TerminalRenderer.screen : theme.palette.accent
            (onSelectedRow ? TerminalRenderer.screen.withAlphaComponent(0.15) : NSColor(hex: 0x0A0D0B)).setFill()
            path.fill()
            fg.setStroke()
            path.lineWidth = 1
            path.stroke()
            if checked {
                drawCheckmark(in: rect, color: fg, lineWidth: 1.7)
            }
        default:
            let fill: NSColor
            let stroke: NSColor
            let checkColor: NSColor
            if checked {
                if onSelectedRow {
                    fill = theme.palette.selectedText.withAlphaComponent(0.92)
                    stroke = theme.palette.selectedText
                    checkColor = accentFill(for: theme)
                } else {
                    fill = accentFill(for: theme)
                    stroke = fill
                    checkColor = Palettes.readable(on: fill).primary
                }
            } else {
                fill = onSelectedRow ? NSColor.white.withAlphaComponent(0.9) : insetSurface(for: theme)
                stroke = onSelectedRow ? theme.palette.selectedText.withAlphaComponent(0.6) : controlBorder(for: theme)
                checkColor = .white
            }
            fill.setFill()
            path.fill()
            stroke.setStroke()
            path.lineWidth = 1
            path.stroke()
            if checked {
                drawCheckmark(in: rect, color: checkColor, lineWidth: 1.8)
            }
        }
    }

    private static func drawCheckmark(in rect: NSRect, color: NSColor, lineWidth: CGFloat) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: rect.minX + rect.width * 0.24, y: rect.minY + rect.height * 0.53))
        p.line(to: NSPoint(x: rect.minX + rect.width * 0.43, y: rect.minY + rect.height * 0.72))
        p.line(to: NSPoint(x: rect.minX + rect.width * 0.77, y: rect.minY + rect.height * 0.28))
        p.lineWidth = lineWidth
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        color.setStroke()
        p.stroke()
    }

    static func drawRadio(_ rect: NSRect, selected: Bool, enabled: Bool, theme: ThemeRenderer) {
        let alpha: CGFloat = enabled ? 1.0 : 0.45
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        defer { NSGraphicsContext.restoreGraphicsState() }

        let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
        switch style(for: theme) {
        case .aqua(let graphite):
            if selected {
                let gel = aquaGel(for: theme, graphite: graphite)
                gel.main.draw(in: circle, angle: 90)
                gel.border.setStroke()
                circle.lineWidth = 1
                circle.stroke()
                gel.selectedText.setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 4.3, dy: 4.3)).fill()
            } else {
                aquaCheckboxOffGrad.draw(in: circle, angle: 90)
                NSColor(hex: 0x7A7A7A).setStroke()
                circle.lineWidth = 1
                circle.stroke()
            }
        case .platinum:
            NSColor.white.setFill()
            circle.fill()
            NSColor.black.setStroke()
            circle.lineWidth = 1
            circle.stroke()
            if selected {
                NSColor.black.setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 4, dy: 4)).fill()
            }
        default:
            if selected {
                let fill = accentFill(for: theme)
                fill.setFill()
                circle.fill()
                Palettes.readable(on: fill).primary.setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 4.3, dy: 4.3)).fill()
            } else {
                insetSurface(for: theme).setFill()
                circle.fill()
                controlBorder(for: theme).setStroke()
                circle.lineWidth = 1
                circle.stroke()
            }
        }
    }

    // MARK: - Status LED (like "Screen Sharing: Off" dot)

    static func drawStatusLED(_ rect: NSRect, active: Bool, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua:
            if active {
                Aqua.orb(rect, .green, glow: false)
            } else {
                let p = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
                Aqua.gradient([(0xBDBDBD, 0), (0xE0E0E0, 0.55), (0xC6C6C6, 1)]).draw(in: p, angle: 90)
                NSColor(hex: 0x8A8A8A).setStroke()
                p.lineWidth = 0.8
                p.stroke()
            }
        case .estudio:
            let p = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            let onColor = (theme as? EstudioRenderer)?.ledColor ?? NSColor(hex: 0xFF6A2A)
            (active ? onColor : NSColor(hex: 0xB8B4AA)).setFill()
            p.fill()
            NSColor(white: 0, alpha: 0.25).setStroke()
            p.lineWidth = 0.8
            p.stroke()
        case .terminal:
            let p = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            if active {
                theme.palette.accent.setFill()
                p.fill()
            } else {
                theme.palette.accent.withAlphaComponent(0.35).setStroke()
                p.lineWidth = 1
                p.stroke()
            }
        default:
            let p = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            let color = active ? NSColor(hex: 0x34C759) : theme.palette.secondaryText.withAlphaComponent(0.35)
            color.setFill()
            p.fill()
            NSColor(white: theme.isDark ? 1 : 0, alpha: 0.2).setStroke()
            p.lineWidth = 0.75
            p.stroke()
        }
    }

    // MARK: - Inset Box, Table Header & Row Selection

    static func drawInsetBox(_ rect: NSRect, theme: ThemeRenderer) {
        let rad: CGFloat = style(for: theme) == .platinum ? 0 : 2
        let path = NSBezierPath(roundedRect: rect, xRadius: rad, yRadius: rad)
        insetSurface(for: theme).setFill()
        path.fill()
        if case .platinum = style(for: theme) {
            PlatinumRenderer.bevel(rect, raised: false)
        } else {
            let stroke = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: max(0, rad - 0.5), yRadius: max(0, rad - 0.5))
            controlBorder(for: theme).setStroke()
            stroke.lineWidth = 1
            stroke.stroke()
        }
    }

    static func drawTableHeader(_ rect: NSRect, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua:
            aquaTableHeaderGrad.draw(in: rect, angle: 90)
        case .platinum:
            PlatinumRenderer.face.setFill(); rect.fill()
            PlatinumRenderer.bevel(rect, raised: true)
        default:
            headerSurface(for: theme).setFill()
            rect.fill()
        }
        controlBorder(for: theme).withAlphaComponent(0.75).setFill()
        NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
    }

    static func drawTableRowSelection(_ rect: NSRect, theme: ThemeRenderer) {
        switch style(for: theme) {
        case .aqua(let graphite):
            aquaGel(for: theme, graphite: graphite).main.draw(in: rect, angle: 90)
        case .platinum:
            ((theme as? PlatinumRenderer)?.highlightFill ?? PlatinumRenderer.lavender).setFill()
            rect.fill()
        case .estudio:
            NSColor(hex: 0x222427).setFill()
            rect.fill()
            ((theme as? EstudioRenderer)?.ledColor ?? NSColor(hex: 0xFF6A2A)).setFill()
            NSRect(x: rect.minX, y: rect.minY + 3, width: 3, height: max(4, rect.height - 6)).fill()
        case .papel:
            NSColor(hex: 0xEAE0CF).setFill()
            rect.fill()
            ((theme as? PapelRenderer)?.accentInk ?? NSColor(hex: 0xB53826)).setFill()
            NSRect(x: rect.minX, y: rect.minY + 3, width: 3, height: max(4, rect.height - 6)).fill()
        case .cianotipo:
            ((theme as? CianotipoRenderer)?.selectionPaper ?? NSColor(hex: 0xE8F3FF)).setFill()
            rect.fill()
        case .terminal:
            theme.palette.accent.setFill()
            rect.fill()
        case .medianoche:
            let fill = NSColor(hex: 0x1E2336).blended(withFraction: 0.25, of: theme.palette.accent) ?? theme.palette.accent
            fill.setFill()
            rect.fill()
            theme.palette.accent.setFill()
            NSRect(x: rect.minX, y: rect.minY + 3, width: 3, height: max(4, rect.height - 6)).fill()
        case .archivo(let dark):
            (dark ? NSColor(hex: 0xF2F2F2) : NSColor(hex: 0x161616)).setFill()
            rect.fill()
            theme.palette.accent.setFill()
            NSRect(x: rect.minX, y: rect.minY + 3, width: 3, height: max(4, rect.height - 6)).fill()
        default:
            theme.palette.accent.setFill()
            rect.fill()
        }
    }

    // MARK: - Search Well & Recessed Field

    static func drawToolbarSearchWell(_ rect: NSRect, theme: ThemeRenderer) {
        let rad = style(for: theme) == .platinum ? 0 : rect.height / 2
        switch style(for: theme) {
        case .aqua:
            NSColor(white: 1, alpha: 0.65).setFill()
            NSBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 1), xRadius: rad, yRadius: rad).fill()
            Aqua.wellOuterGradient.draw(in: NSBezierPath(roundedRect: rect, xRadius: rad, yRadius: rad), angle: 90)
            let inner = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: rad - 1, yRadius: rad - 1)
            NSColor.white.setFill()
            inner.fill()
        case .platinum:
            NSColor.white.setFill(); rect.fill()
            PlatinumRenderer.bevel(rect, raised: false)
        case .estudio:
            let p = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
            NSColor(hex: 0x1B1D1F).setFill(); p.fill()
            NSColor(hex: 0x111214).setStroke(); p.lineWidth = 1; p.stroke()
        default:
            let p = NSBezierPath(roundedRect: rect, xRadius: rad, yRadius: rad)
            insetSurface(for: theme).setFill(); p.fill()
            controlBorder(for: theme).setStroke()
            let stroke = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: max(0, rad - 0.5), yRadius: max(0, rad - 0.5))
            stroke.lineWidth = 1
            stroke.stroke()
        }

        let iconColor: NSColor
        if let estudio = theme as? EstudioRenderer {
            iconColor = estudio.ledColor
        } else {
            iconColor = theme.palette.secondaryText
        }
        SymbolImage.draw("magnifyingglass", pointSize: 11, color: iconColor, weight: .semibold,
                         at: NSPoint(x: rect.minX + 12, y: rect.midY))
    }

    static func drawRecessedField(_ rect: NSRect, theme: ThemeRenderer) {
        let rad: CGFloat = style(for: theme) == .platinum ? 0 : 2.5
        let path = NSBezierPath(roundedRect: rect, xRadius: rad, yRadius: rad)
        switch style(for: theme) {
        case .aqua:
            NSColor.white.setFill(); path.fill()
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            Aqua.wellInnerShadow.draw(in: NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 3), angle: 90)
            NSGraphicsContext.restoreGraphicsState()
            NSColor(hex: 0x8F8F8F).setStroke()
            let stroke = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: rad, yRadius: rad)
            stroke.lineWidth = 1
            stroke.stroke()
        case .platinum:
            NSColor.white.setFill(); rect.fill()
            PlatinumRenderer.bevel(rect, raised: false)
        default:
            insetSurface(for: theme).setFill(); path.fill()
            controlBorder(for: theme).setStroke()
            let stroke = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: rad, yRadius: rad)
            stroke.lineWidth = 1
            stroke.stroke()
        }
    }

    // MARK: - Padlock Icon (classic Sharing lock)

    static func drawPadlock(_ rect: NSRect, locked: Bool, theme: ThemeRenderer) {
        if case .aqua = style(for: theme) {
            // Classic brass padlock (in flipped coordinates, clockwise: false arches upward)
            let body = NSRect(x: rect.minX + 2, y: rect.minY + 10, width: 15, height: 12)
            let shackle = NSBezierPath()
            if locked {
                shackle.move(to: NSPoint(x: body.minX + 3, y: body.minY + 1))
                shackle.line(to: NSPoint(x: body.minX + 3, y: rect.minY + 7))
                shackle.appendArc(withCenter: NSPoint(x: body.midX, y: rect.minY + 7), radius: 4.5,
                                  startAngle: 180, endAngle: 0, clockwise: false)
                shackle.line(to: NSPoint(x: body.maxX - 3, y: body.minY + 1))
            } else {
                shackle.move(to: NSPoint(x: body.maxX - 3, y: body.minY + 1))
                shackle.line(to: NSPoint(x: body.maxX - 3, y: rect.minY + 6.5))
                shackle.appendArc(withCenter: NSPoint(x: body.maxX + 1.5, y: rect.minY + 6.5), radius: 4.5,
                                  startAngle: 180, endAngle: 0, clockwise: false)
                shackle.line(to: NSPoint(x: body.maxX + 6, y: rect.minY + 9.5))
            }
            NSColor(hex: 0x6E6E6E).setStroke()
            shackle.lineWidth = 2.4
            shackle.lineCapStyle = .round
            shackle.stroke()
            NSColor(hex: 0xD8D8D8).setStroke()
            shackle.lineWidth = 1.0
            shackle.stroke()

            let bp = NSBezierPath(roundedRect: body, xRadius: 2, yRadius: 2)
            Aqua.gradient([(0xF4D57A, 0), (0xD9A238, 0.5), (0xB87E1E, 1)]).draw(in: bp, angle: 0)
            NSColor(hex: 0x7A5210).setStroke()
            bp.lineWidth = 0.9
            bp.stroke()
            // Subtle horizontal grooves
            NSColor(hex: 0x9E6C18, alpha: 0.45).setFill()
            NSRect(x: body.minX + 2, y: body.minY + 4, width: body.width - 4, height: 1).fill()
            NSRect(x: body.minX + 2, y: body.minY + 7, width: body.width - 4, height: 1).fill()
            return
        }

        let symbol = locked ? "lock.fill" : "lock.open.fill"
        let color = locked ? accentFill(for: theme) : theme.palette.secondaryText
        SymbolImage.draw(symbol, pointSize: 15, color: color, weight: .semibold,
                         at: NSPoint(x: rect.midX, y: rect.midY))
    }
}

extension SettingsChrome.Style: Equatable {}
