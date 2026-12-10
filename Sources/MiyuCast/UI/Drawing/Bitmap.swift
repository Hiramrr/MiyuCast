import AppKit

/// Off-screen drawing into a small bitmap, with a flipped context (y grows downwards) like the
/// views, so the same drawing helpers work on screen and in cached images.
enum Bitmap {
    static func render(width: CGFloat, height: CGFloat, scale: CGFloat = 2, _ draw: (NSRect) -> Void) -> NSImage {
        let size = NSSize(width: width, height: height)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: max(1, Int((width * scale).rounded())),
                                         pixelsHigh: max(1, Int((height * scale).rounded())), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else {
            return NSImage(size: size)
        }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            ctx.cgContext.translateBy(x: 0, y: height)
            ctx.cgContext.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
            draw(NSRect(origin: .zero, size: size))
        }
        NSGraphicsContext.restoreGraphicsState()
        let img = NSImage(size: size)
        img.addRepresentation(rep)
        return img
    }

    /// A square bitmap, the size of an icon.
    static func render(size: CGFloat, scale: CGFloat = 2, _ draw: (NSRect) -> Void) -> NSImage {
        render(width: size, height: size, scale: scale, draw)
    }
}
