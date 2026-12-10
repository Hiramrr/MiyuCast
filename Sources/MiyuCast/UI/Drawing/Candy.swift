import AppKit
import MiyuCore

/// The buttons of hiram's site («archivo»), redrawn with AppKit from its CSS:
/// round candy buttons (`.candy`) and glossy pills (`.mbtn`, `.mbtn.is-active`).
/// Offsets are given like CSS (positive y goes down); drawing assumes flipped views.
enum Candy {
    /// `color-mix(in srgb, a p, b)`.
    static func mix(_ a: NSColor, _ p: CGFloat, _ b: NSColor) -> NSColor {
        a.blended(withFraction: 1 - p, of: b) ?? a
    }

    private static let ink = NSColor(hex: 0x25303B)
    private static let glyphInk = NSColor(hex: 0x100D24)
    private static let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let pillActiveGradient = NSGradient(
        colorsAndLocations: (NSColor(hex: 0x3A3A3A), 0), (NSColor(hex: 0x1C1C1C), 0.55), (NSColor(hex: 0x0C0C0C), 1))!
    private static let pillInactiveGradient = NSGradient(
        colorsAndLocations: (.white, 0), (NSColor(hex: 0xF3F3F3), 0.55), (NSColor(hex: 0xDDDDDD), 1))!
    private static let pillActiveGlow = CGGradient(
        colorsSpace: srgbSpace,
        colors: [NSColor(white: 1, alpha: 0.28).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray,
        locations: [0, 0.85])!
    private static let candyTopGlow = CGGradient(
        colorsSpace: srgbSpace,
        colors: [NSColor(white: 1, alpha: 0.70).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray,
        locations: [0, 0.9])!
    private static let candyBottomGlow = CGGradient(
        colorsSpace: srgbSpace,
        colors: [NSColor(white: 1, alpha: 0.50).cgColor, NSColor(white: 1, alpha: 0).cgColor] as CFArray,
        locations: [0, 0.9])!
    private static let glyphShadow: NSShadow = {
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 1, alpha: 0.25)
        sh.shadowOffset = NSSize(width: 0, height: -1)
        sh.shadowBlurRadius = 0
        return sh
    }()
    private static var grainCache: [Int: NSColor] = [:]
    /// Cached rendered pill bitmaps keyed by "(w×h×active)" to avoid 4 shadow passes per row/keycap draw.
    private static let pillCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 16
        return c
    }()
    private static let pillPad: CGFloat = 10

    static func purgeCache() {
        pillCache.removeAllObjects()
    }

    /// Candy colors of the site (blue, orange, purple, yellow, indigo, the grey of `.back`) and a
    /// few more in the same key for the command colors it does not use.
    static func color(_ c: OrbColor) -> NSColor {
        switch c {
        case .blue: return NSColor(hex: 0x28C6FF)
        case .orange: return NSColor(hex: 0xFF9438)
        case .purple: return NSColor(hex: 0xCB78FF)
        case .yellow: return NSColor(hex: 0xFFE139)
        case .teal: return NSColor(hex: 0x7182FF)
        case .graphite: return NSColor(hex: 0xE2E2E2)
        case .red: return NSColor(hex: 0xFF6B6B)
        case .green: return NSColor(hex: 0x5EDB8C)
        case .pink: return NSColor(hex: 0xFF7AC8)
        }
    }

    /// `.candy`: a round glossy button of color `c` with an SF Symbol in dark ink.
    static func button(_ rect: NSRect, color c: NSColor, symbol: String?, symbolScale: CGFloat = 0.48) {
        let path = NSBezierPath(ovalIn: rect)
        // box-shadow: 0 2px 5px #0000001f, 0 1px 1px #ffffffb3
        dropShadow(path, fill: c, color: NSColor(white: 1, alpha: 0.7), dy: 1, blur: 1)
        dropShadow(path, fill: c, color: NSColor(white: 0, alpha: 0.12), dy: 2, blur: 5)

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        // linear-gradient(mix(c 82%, #fff), c 42%, c 70%, mix(c 84%, #fff))
        NSGradient(colorsAndLocations: (mix(c, 0.82, .white), 0), (c, 0.42), (c, 0.70), (mix(c, 0.84, .white), 1))!
            .draw(in: rect, angle: 90)
        // radial-gradient(ellipse 70% 28% at 50% 2%, #ffffffb3, #ffffff00 90%)
        glow(in: rect, at: NSPoint(x: 0.5, y: 0.02), radii: NSSize(width: 0.70, height: 0.28), gradient: candyTopGlow)
        // radial-gradient(ellipse 80% 45% at 50% 108%, #ffffff80, #ffffff00 90%)
        glow(in: rect, at: NSPoint(x: 0.5, y: 1.08), radii: NSSize(width: 0.80, height: 0.45), gradient: candyBottomGlow)
        // inset 0 2px 3px #ffffff8c, inset 0 -2px 4px mix(c 78%, #25303b)
        innerShadow(path, color: NSColor(white: 1, alpha: 0.55), dy: 2, blur: 3)
        innerShadow(path, color: mix(c, 0.78, ink), dy: -2, blur: 4)
        NSGraphicsContext.restoreGraphicsState()
        // inset 0 0 0 1px mix(c 64%, #25303b)
        ring(rect, radius: rect.width / 2, color: mix(c, 0.64, ink))

        guard let symbol else { return }
        // color: mix(c 18%, #100d24); filter: drop-shadow(0 1px 0 #ffffff40)
        NSGraphicsContext.saveGraphicsState()
        glyphShadow.set()
        SymbolImage.draw(symbol, pointSize: rect.height * symbolScale, color: mix(c, 0.18, glyphInk),
                                 weight: .bold, at: NSPoint(x: rect.midX, y: rect.midY))
        NSGraphicsContext.restoreGraphicsState()
    }

    /// `.mbtn` (white, `active: false`) or `.mbtn.is-active` (black). Fully rounded unless
    /// `radius` is given (the app grid's tall cells would turn into ovals).
    /// Cached into a small bitmap per `(width, height, active, radius)` so scrolling/arrowing blits in one call.
    static func pill(_ rect: NSRect, active: Bool, radius: CGFloat? = nil) {
        guard rect.width > 1, rect.height > 1 else { return }
        let w = Int((rect.width * 2).rounded()), h = Int((rect.height * 2).rounded())
        let key = "\(w)x\(h)x\(active ? 1 : 0)x\(Int(radius ?? 0))" as NSString
        let pad = pillPad
        let img: NSImage
        if let cached = pillCache.object(forKey: key) {
            img = cached
        } else {
            let totalW = rect.width + pad * 2
            let totalH = rect.height + pad * 2
            let rendered = Bitmap.render(width: totalW, height: totalH) { _ in
                drawPillUncached(NSRect(x: pad, y: pad, width: rect.width, height: rect.height), active: active, radius: radius)
            }
            pillCache.setObject(rendered, forKey: key)
            img = rendered
        }
        img.draw(in: NSRect(x: rect.minX - pad, y: rect.minY - pad, width: rect.width + pad * 2, height: rect.height + pad * 2),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private static func drawPillUncached(_ rect: NSRect, active: Bool, radius: CGFloat?) {
        let rad = min(radius ?? rect.height / 2, rect.height / 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: rad, yRadius: rad)
        if active {
            // 0 2px 5px rgba(0,0,0,.28)
            dropShadow(path, fill: .black, color: NSColor(white: 0, alpha: 0.28), dy: 2, blur: 5)
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            pillActiveGradient.draw(in: rect, angle: 90)
            // radial-gradient(ellipse 75% 35% at 50% 0%, rgba(255,255,255,.28), transparent 85%)
            glow(in: rect, at: NSPoint(x: 0.5, y: 0), radii: NSSize(width: 0.75, height: 0.35), gradient: pillActiveGlow)
            innerShadow(path, color: NSColor(white: 1, alpha: 0.2), dy: 2, blur: 2)
            innerShadow(path, color: NSColor(white: 0, alpha: 0.55), dy: -2, blur: 4)
            NSGraphicsContext.restoreGraphicsState()
            ring(rect, radius: rad, color: NSColor(white: 1, alpha: 0.2))
        } else {
            // 0 2px 4px rgba(0,0,0,.22)
            dropShadow(path, fill: .white, color: NSColor(white: 0, alpha: 0.22), dy: 2, blur: 4)
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            pillInactiveGradient.draw(in: rect, angle: 90)
            innerShadow(path, color: NSColor(white: 0, alpha: 0.12), dy: -3, blur: 5)
            innerShadow(path, color: .white, dy: 2, blur: 2)
            NSGraphicsContext.restoreGraphicsState()
            ring(rect, radius: rad, color: NSColor(white: 0, alpha: 0.28))
        }
    }

    // MARK: - CSS pieces

    /// `inset 0 0 0 1px color`.
    private static func ring(_ rect: NSRect, radius: CGFloat, color: NSColor) {
        let p = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius - 0.5, yRadius: radius - 0.5)
        p.lineWidth = 1
        color.setStroke()
        p.stroke()
    }

    /// An outer box-shadow: the shape filled once with a shadow (the fill is painted over later).
    private static func dropShadow(_ path: NSBezierPath, fill: NSColor, color: NSColor, dy: CGFloat, blur: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = color
        sh.shadowOffset = NSSize(width: 0, height: -dy)
        sh.shadowBlurRadius = blur
        sh.set()
        fill.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// An inset box-shadow: the outside of the shape casts a shadow into it. Call with the shape as clip.
    private static func innerShadow(_ path: NSBezierPath, color: NSColor, dy: CGFloat, blur: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = color
        sh.shadowOffset = NSSize(width: 0, height: -dy)
        sh.shadowBlurRadius = blur
        sh.set()
        let outside = NSBezierPath(rect: path.bounds.insetBy(dx: -abs(dy) - blur * 3, dy: -abs(dy) - blur * 3))
        outside.append(path.reversed)
        outside.windingRule = .evenOdd
        NSColor.black.setFill()
        outside.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    /// `radial-gradient(ellipse rx ry at x y, white alpha, transparent end)`, all relative to `rect`.
    private static func glow(in rect: NSRect, at c: NSPoint, radii: NSSize, gradient: CGGradient) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: rect.minX + rect.width * c.x, y: rect.minY + rect.height * c.y)
        ctx.scaleBy(x: rect.width * radii.width, y: rect.height * radii.height)
        ctx.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        ctx.restoreGState()
    }

    // MARK: - Paper grain

    /// The site's `body::after` noise: black specks of random opacity, `alpha` overall.
    static func grain(alpha: CGFloat) -> NSColor {
        let key = Int((alpha * 1000).rounded())
        if let cached = grainCache[key] { return cached }
        let n = 128
        var px = [UInt8](repeating: 0, count: n * n * 4)
        var rng = SystemRandomNumberGenerator()
        for i in 0..<(n * n) {
            // feColorMatrix "… 0 0 0 1.45 -.3": alpha = 1.45·noise − 0.3
            let a = max(0, min(1, 1.45 * Double.random(in: 0...1, using: &rng) - 0.3)) * Double(alpha)
            px[i * 4 + 3] = UInt8((a * 255).rounded())   // premultiplied black
        }
        let cgImage: CGImage = px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                space: srgbSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            return ctx.makeImage()!
        }
        let img = NSImage(cgImage: cgImage, size: NSSize(width: n / 2, height: n / 2))
        let color = NSColor(patternImage: img)
        grainCache[key] = color
        return color
    }
}
