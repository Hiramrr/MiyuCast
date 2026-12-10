import AppKit
import MiyuCore

/// Hand-drawn Mac OS X "Aqua" look (10.0–10.4 era): lickable gel, pinstripes, brushed
/// metal bars and glossy orbs. All drawing assumes a flipped view (y grows downwards),
/// so gradients use angle 90 to go top → bottom.
enum Aqua {
    private static var fontCache: [Int: NSFont] = [:]

    static func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        let key = Int((size * 10).rounded()) * 2 + (bold ? 1 : 0)
        if let f = fontCache[key] { return f }
        let f = NSFont(name: bold ? "LucidaGrande-Bold" : "LucidaGrande", size: size)
            ?? (bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size))
        fontCache[key] = f
        return f
    }

    static func gradient(_ stops: [(UInt32, CGFloat)], alpha: CGFloat = 1) -> NSGradient {
        let colors = stops.map { NSColor(hex: $0.0, alpha: alpha) }
        let locs = stops.map(\.1)
        return NSGradient(colors: colors, atLocations: locs, colorSpace: .sRGB)!
    }

    // Classic Aqua blue gel: light top, darker mid band, glowing bottom.
    static let blueGel = gradient([(0x7DB5F2, 0), (0x4F92E6, 0.48), (0x2D74D8, 0.52), (0x4C98EE, 0.85), (0x86C4FF, 1)])
    static let blueGelSide = gradient([(0x2F73D6, 0), (0x74B4F6, 0.35), (0x8DC5FA, 0.5), (0x4F93E8, 1)])
    static let metal = gradient([(0xF0F0F0, 0), (0xDCDCDC, 0.5), (0xC6C6C6, 1)])
    static let footerMetal = gradient([(0xE4E4E4, 0), (0xCFCFCF, 0.5), (0xBDBDBD, 1)])
    static let capsule = gradient([(0xFFFFFF, 0), (0xF1F1F1, 0.5), (0xDADADA, 0.51), (0xE9E9E9, 1)])
    static let keycapGradient = gradient([(0xFFFFFF, 0), (0xE6E6E6, 1)])
    static let wellOuterGradient = gradient([(0x6E6E6E, 0), (0xA9A9A9, 1)])
    static let wellInnerShadow = NSGradient(starting: NSColor(white: 0, alpha: 0.22), ending: NSColor(white: 0, alpha: 0))!
    static let listEdgeShadow = NSGradient(starting: NSColor(white: 0, alpha: 0.12), ending: NSColor(white: 0, alpha: 0))!
    static let scrollerTrackGradient = gradient([(0xC9C9C9, 0), (0xF4F4F4, 0.4), (0xFFFFFF, 1)])
    static let gloss = NSGradient(starting: NSColor(white: 1, alpha: 0.92), ending: NSColor(white: 1, alpha: 0.12))!
    static let softGloss = NSGradient(starting: NSColor(white: 1, alpha: 0.55), ending: NSColor(white: 1, alpha: 0.04))!

    static let rowStripe = NSColor(hex: 0xEDF3FE)
    static let highlightBlue = NSColor(hex: 0x1A56C9)
    private static let pinstripeLight = NSColor(hex: 0xEFEFEF)
    private static let pinstripeDark = NSColor(hex: 0xE5E5E5)
    private static let gelShadow: NSShadow = {
        let sh = NSShadow()
        sh.shadowColor = NSColor(hex: 0x0A2A66, alpha: 0.35)
        sh.shadowOffset = NSSize(width: 0, height: -1)
        sh.shadowBlurRadius = 2
        return sh
    }()
    private static let symbolShadow: NSShadow = {
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0, alpha: 0.35)
        sh.shadowOffset = NSSize(width: 0, height: -0.5)
        sh.shadowBlurRadius = 1
        return sh
    }()
    static let defaultEngraved: NSShadow = engraved()
    private static let capsuleSelectedAttrs: [NSAttributedString.Key: Any] = [
        .font: font(9.5, bold: true),
        .foregroundColor: NSColor.white,
    ]
    private static let capsuleNormalAttrs: [NSAttributedString.Key: Any] = [
        .font: font(9.5, bold: true),
        .foregroundColor: NSColor(hex: 0x4B4B4B),
    ]
    private static let keycapAttrs: [NSAttributedString.Key: Any] = [
        .font: font(10, bold: true),
        .foregroundColor: NSColor(hex: 0x3A3A3A),
    ]

    /// Drawn as plain lines (a pattern image leaves seams on Retina screens), batched in one CG call.
    static func pinstripes(_ rect: NSRect) {
        pinstripeLight.setFill()
        rect.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        var rects: [CGRect] = []
        rects.reserveCapacity(Int(rect.height / 4) + 2)
        var y = (rect.minY / 4).rounded(.down) * 4 + 2
        while y < rect.maxY {
            let r = NSRect(x: rect.minX, y: max(y, rect.minY), width: rect.width, height: 2).intersection(rect)
            if !r.isEmpty { rects.append(r) }
            y += 4
        }
        guard !rects.isEmpty else { return }
        pinstripeDark.setFill()
        ctx.fill(rects)
    }

    /// A lickable gel capsule (selection pills, buttons).
    static func gel(_ rect: NSRect, radius: CGFloat, gradient: NSGradient = blueGel, border: NSColor = NSColor(hex: 0x1F4FA3),
                    shine: NSGradient = softGloss) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        gelShadow.set()
        gradient.draw(in: path, angle: 90)
        NSGraphicsContext.restoreGraphicsState()

        let gr = NSRect(x: rect.minX + radius * 0.6, y: rect.minY + 1.5,
                        width: rect.width - radius * 1.2, height: rect.height * 0.44)
        let gp = NSBezierPath(roundedRect: gr, xRadius: min(radius * 0.8, gr.height / 2), yRadius: min(radius * 0.8, gr.height / 2))
        shine.draw(in: gp, angle: 90)

        let bp = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius - 0.5, yRadius: radius - 0.5)
        bp.lineWidth = 1
        border.setStroke()
        bp.stroke()
    }

    /// Glossy sphere (traffic lights, command icons, app icon).
    static func orb(_ rect: NSRect, _ color: OrbColor, glow: Bool = true) {
        let (dark, light) = color.colors
        let path = NSBezierPath(ovalIn: rect)
        if glow {
            NSGraphicsContext.saveGraphicsState()
            let sh = NSShadow()
            sh.shadowColor = NSColor(white: 0, alpha: 0.35)
            sh.shadowOffset = NSSize(width: 0, height: -max(0.5, rect.height * 0.03))
            sh.shadowBlurRadius = max(1, rect.height * 0.06)
            sh.set()
            NSColor(hex: dark).setFill()
            path.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        let base = NSGradient(colorsAndLocations: (NSColor(hex: light), 0), (NSColor(hex: dark).blended(withFraction: 0.25, of: NSColor(hex: light))!, 0.55), (NSColor(hex: dark), 1))!
        base.draw(in: path, relativeCenterPosition: NSPoint(x: 0, y: 0.75))

        let h = rect.height, w = rect.width
        let gr = NSRect(x: rect.minX + w * 0.18, y: rect.minY + h * 0.04, width: w * 0.64, height: h * 0.46)
        gloss.draw(in: NSBezierPath(ovalIn: gr), angle: 90)

        NSColor(hex: dark, alpha: 0.9).setStroke()
        let bp = NSBezierPath(ovalIn: rect.insetBy(dx: 0.35, dy: 0.35))
        bp.lineWidth = max(0.6, rect.width * 0.025)
        bp.stroke()
    }

    static func symbol(_ name: String, in rect: NSRect, color: NSColor = .white, scale: CGFloat = 0.5) {
        let cfg = NSImage.SymbolConfiguration(pointSize: rect.height * scale, weight: .bold)
            .applying(.init(paletteColors: [color]))
        guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { return }
        let s = img.size
        let r = NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height)
        NSGraphicsContext.saveGraphicsState()
        symbolShadow.set()
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Small graphite capsule with text (kind badges, keycaps).
    @discardableResult
    static func capsule(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool, height: CGFloat = 16) -> CGFloat {
        let attrs = selected ? capsuleSelectedAttrs : capsuleNormalAttrs
        let size = (text as NSString).size(withAttributes: attrs)
        let w = ceil(size.width) + 14
        let rect = NSRect(x: rightX - w, y: midY - height / 2, width: w, height: height)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: height / 2, yRadius: height / 2)
        if selected {
            NSColor(white: 1, alpha: 0.22).setFill(); path.fill()
            NSColor(white: 1, alpha: 0.65).setStroke()
        } else {
            capsule.draw(in: path, angle: 90)
            NSColor(hex: 0x9C9C9C).setStroke()
        }
        path.lineWidth = 1
        path.stroke()
        ThemeRenderer.drawOptical(text, in: rect, attributes: attrs)
        return w
    }

    static func keycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs = keycapAttrs
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(18, ceil(size.width) + 9)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        keycapGradient.draw(in: path, angle: 90)
        NSColor(hex: 0x8D8D8D).setStroke(); path.lineWidth = 1; path.stroke()
        NSColor(white: 1, alpha: 0.9).setStroke()
        let hl = NSBezierPath(); hl.move(to: NSPoint(x: rect.minX + 3, y: rect.minY + 1.5)); hl.line(to: NSPoint(x: rect.maxX - 3, y: rect.minY + 1.5)); hl.stroke()
        ThemeRenderer.drawOptical(glyph, in: rect, attributes: attrs)
        return w
    }

    static func engraved(_ color: NSColor = NSColor(white: 1, alpha: 0.85)) -> NSShadow {
        let s = NSShadow()
        s.shadowColor = color
        s.shadowOffset = NSSize(width: 0, height: -1)
        s.shadowBlurRadius = 0
        return s
    }
}
