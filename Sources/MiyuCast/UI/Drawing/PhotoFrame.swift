import AppKit

/// Pictures shown like a printed photo: row thumbnails and the side preview.
enum PhotoFrame {
    /// Aspect-fit image with a white photo border and a soft drop shadow.
    /// `fill` crops the picture to the box (row thumbnails), otherwise it is shown whole.
    static func draw(_ img: NSImage, in box: NSRect, frame: CGFloat, fill: Bool = false) {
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
}
