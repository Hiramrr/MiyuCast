import AppKit

/// SF Symbols drawn by the themes and the drawing helpers.
enum SymbolImage {
    private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 48
        return c
    }()

    /// Draws an SF Symbol centered on `center`, tinted `color`. Rendered symbols are cached.
    static func draw(_ name: String, pointSize: CGFloat, color: NSColor, weight: NSFont.Weight = .semibold, at center: NSPoint) {
        guard let img = image(name, pointSize: pointSize, color: color, weight: weight) else { return }
        let s = img.size
        img.draw(in: NSRect(x: center.x - s.width / 2, y: center.y - s.height / 2, width: s.width, height: s.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private static func image(_ name: String, pointSize: CGFloat, color: NSColor, weight: NSFont.Weight) -> NSImage? {
        let key = cacheKey(name, pointSize: pointSize, color: color, weight: weight)
        if let key, let cached = cache.object(forKey: key) { return cached }
        let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight).applying(.init(paletteColors: [color]))
        guard let built = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { return nil }
        if let key { cache.setObject(built, forKey: key) }
        return built
    }

    /// nil for colors without sRGB components (dynamic/pattern colors): those are not cached.
    private static func cacheKey(_ name: String, pointSize: CGFloat, color: NSColor, weight: NSFont.Weight) -> NSString? {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((v * 255).rounded()) }
        let rgba = "\(byte(c.redComponent)),\(byte(c.greenComponent)),\(byte(c.blueComponent)),\(byte(c.alphaComponent))"
        return "\(name)|\(Int((pointSize * 10).rounded()))|\(Int((weight.rawValue * 100).rounded()))|\(rgba)" as NSString
    }
}
