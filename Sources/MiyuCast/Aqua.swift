import AppKit
import QuickLookThumbnailing

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

/// Hand-drawn Mac OS X "Aqua" look (10.0–10.4 era): lickable gel, pinstripes, brushed
/// metal bars and glossy orbs. All drawing assumes a flipped view (y grows downwards),
/// so gradients use angle 90 to go top → bottom.
enum Aqua {
    static func font(_ size: CGFloat, bold: Bool = false) -> NSFont {
        NSFont(name: bold ? "LucidaGrande-Bold" : "LucidaGrande", size: size)
            ?? (bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size))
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
    static let gloss = NSGradient(starting: NSColor(white: 1, alpha: 0.92), ending: NSColor(white: 1, alpha: 0.12))!
    static let softGloss = NSGradient(starting: NSColor(white: 1, alpha: 0.55), ending: NSColor(white: 1, alpha: 0.04))!

    static let rowStripe = NSColor(hex: 0xEDF3FE)
    static let highlightBlue = NSColor(hex: 0x1A56C9)

    /// Drawn as plain lines (a pattern image leaves seams on Retina screens).
    static func pinstripes(_ rect: NSRect) {
        NSColor(hex: 0xEFEFEF).setFill()
        rect.fill()
        NSColor(hex: 0xE5E5E5).setFill()
        var y = (rect.minY / 4).rounded(.down) * 4 + 2
        while y < rect.maxY {
            NSRect(x: rect.minX, y: max(y, rect.minY), width: rect.width, height: 2).intersection(rect).fill()
            y += 4
        }
    }

    /// A lickable gel capsule (selection pills, buttons).
    static func gel(_ rect: NSRect, radius: CGFloat, gradient: NSGradient = blueGel, border: NSColor = NSColor(hex: 0x1F4FA3),
                    shine: NSGradient = softGloss) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = NSColor(hex: 0x0A2A66, alpha: 0.35)
        sh.shadowOffset = NSSize(width: 0, height: -1)
        sh.shadowBlurRadius = 2
        sh.set()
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
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0, alpha: 0.35)
        sh.shadowOffset = NSSize(width: 0, height: -0.5)
        sh.shadowBlurRadius = 1
        sh.set()
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Small graphite capsule with text (kind badges, keycaps).
    @discardableResult
    static func capsule(_ text: String, rightX: CGFloat, midY: CGFloat, selected: Bool, height: CGFloat = 16) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font(9.5, bold: true),
            .foregroundColor: selected ? NSColor.white : NSColor(hex: 0x4B4B4B),
        ]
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
        (text as NSString).draw(at: NSPoint(x: rect.minX + 7, y: rect.midY - size.height / 2), withAttributes: attrs)
        return w
    }

    static func keycap(_ glyph: String, at p: NSPoint) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font(10, bold: true), .foregroundColor: NSColor(hex: 0x3A3A3A)]
        let size = (glyph as NSString).size(withAttributes: attrs)
        let w = max(18, ceil(size.width) + 9)
        let rect = NSRect(x: p.x, y: p.y, width: w, height: 16)
        let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        gradient([(0xFFFFFF, 0), (0xE6E6E6, 1)]).draw(in: path, angle: 90)
        NSColor(hex: 0x8D8D8D).setStroke(); path.lineWidth = 1; path.stroke()
        NSColor(white: 1, alpha: 0.9).setStroke()
        let hl = NSBezierPath(); hl.move(to: NSPoint(x: rect.minX + 3, y: rect.minY + 1.5)); hl.line(to: NSPoint(x: rect.maxX - 3, y: rect.minY + 1.5)); hl.stroke()
        (glyph as NSString).draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attrs)
        return w
    }

    static func engraved(_ color: NSColor = NSColor(white: 1, alpha: 0.85)) -> NSShadow {
        let s = NSShadow()
        s.shadowColor = color
        s.shadowOffset = NSSize(width: 0, height: -1)
        s.shadowBlurRadius = 0
        return s
    }

    /// The app icon: a big blue gel orb with a magnifier.
    static func drawAppIcon(size: CGFloat) {
        let r = NSRect(x: size * 0.08, y: size * 0.08, width: size * 0.84, height: size * 0.84)
        orb(r, .blue)
        symbol("sparkle.magnifyingglass", in: r, color: .white, scale: 0.42)
    }
}

/// Icons are rendered once into small 32pt bitmaps; the original multi-resolution
/// NSImages from NSWorkspace are dropped immediately to keep memory low.
final class IconCache {
    static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()
    private var pending = Set<String>()
    private let queue = DispatchQueue(label: "miyucast.icons", qos: .userInitiated)
    var onLoad: (() -> Void)?

    init() { cache.countLimit = 160 }

    func image(for spec: IconSpec, size: CGFloat = 32) -> NSImage? {
        let key = spec.cacheKey as NSString
        if let img = cache.object(forKey: key) { return img }
        switch spec {
        case .orb(let sym, let color):
            let img = render(size: size) { r in
                Aqua.orb(r.insetBy(dx: 2, dy: 2), color)
                Aqua.symbol(sym, in: r.insetBy(dx: 2, dy: 2), scale: 0.44)
            }
            cache.setObject(img, forKey: key)
            return img
        case .file(let path):
            guard pending.insert(path).inserted else { return nil }
            queue.async {
                let img = autoreleasepool { () -> NSImage in
                    let icon = NSWorkspace.shared.icon(forFile: path)
                    return self.render(size: size) { r in
                        icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                    }
                }
                DispatchQueue.main.async {
                    self.cache.setObject(img, forKey: key)
                    self.pending.remove(path)
                    self.onLoad?()
                }
            }
            return nil
        case .thumbnail(let path):
            guard pending.insert(key as String).inserted else { return nil }
            // Thumbnails are generated by the Quick Look service in its own process.
            let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: CGSize(width: size * 3, height: size * 3),
                                                   scale: 2, representationTypes: [.icon, .thumbnail])
            QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
                self.queue.async {
                    let img = autoreleasepool { () -> NSImage in
                        guard let rep else {
                            let icon = NSWorkspace.shared.icon(forFile: path)
                            return self.render(size: size) { r in
                                icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                            }
                        }
                        let isPhoto = rep.type == .thumbnail
                        let src = rep.nsImage
                        return self.render(size: size) { r in
                            if isPhoto { Self.drawPhoto(src, in: r.insetBy(dx: 2, dy: 2), frame: 1.5, fill: true) }
                            else { src.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
                        }
                    }
                    DispatchQueue.main.async {
                        self.cache.setObject(img, forKey: key)
                        self.pending.remove(key as String)
                        self.onLoad?()
                    }
                }
            }
            return nil
        }
    }

    /// Aspect-fit image with a white photo border and a soft drop shadow.
    /// `fill` crops the picture to the box (row thumbnails), otherwise it is shown whole.
    static func drawPhoto(_ img: NSImage, in box: NSRect, frame: CGFloat, fill: Bool = false) {
        let s = img.size
        guard s.width > 0, s.height > 0 else { return }
        let inner = box.insetBy(dx: frame, dy: frame)
        let k = fill ? max(inner.width / s.width, inner.height / s.height) : min(inner.width / s.width, inner.height / s.height)
        let w = s.width * k, h = s.height * k
        let r = fill ? inner : NSRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h)
        // source rect that, scaled by k, exactly covers r (center crop)
        let srcRect = fill ? NSRect(x: (s.width - r.width / k) / 2, y: (s.height - r.height / k) / 2,
                                    width: r.width / k, height: r.height / k) : .zero
        let outer = r.insetBy(dx: -frame, dy: -frame)
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = NSColor(white: 0, alpha: 0.4)
        sh.shadowOffset = NSSize(width: 0, height: -max(0.5, frame * 0.6))
        sh.shadowBlurRadius = max(1, frame * 1.5)
        sh.set()
        NSColor.white.setFill()
        outer.fill()
        NSGraphicsContext.restoreGraphicsState()
        img.draw(in: r, from: srcRect, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSColor(white: 0, alpha: 0.18).setStroke()
        NSBezierPath(rect: outer.insetBy(dx: 0.25, dy: 0.25)).stroke()
    }

    func purge() { cache.removeAllObjects() }


    func render(size: CGFloat, scale: CGFloat = 2, _ draw: (NSRect) -> Void) -> NSImage {
        let px = Int(size * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: size, height: size)
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        // Flip so the Aqua helpers (which assume a flipped view) draw the right way up.
        ctx.cgContext.translateBy(x: 0, y: size)
        ctx.cgContext.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
        draw(NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: NSSize(width: size, height: size))
        img.addRepresentation(rep)
        return img
    }
}
