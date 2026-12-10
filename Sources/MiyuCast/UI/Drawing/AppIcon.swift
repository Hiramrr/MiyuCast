import AppKit

/// MiyuCast's own icon: a glossy blue Aqua glass orb with a sparkle magnifier.
enum AppIcon {
    private static let artwork: NSImage? = {
        let fm = FileManager.default
        if let r = Bundle.main.resourceURL?.appendingPathComponent("AppIcon.png"),
           fm.fileExists(atPath: r.path),
           let img = NSImage(contentsOf: r) {
            return img
        }
        let src = URL(fileURLWithPath: #filePath) // …/Sources/MiyuCast/UI/Drawing/AppIcon.swift
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/AppIcon.png")
        return fm.fileExists(atPath: src.path) ? NSImage(contentsOf: src) : nil
    }()

    /// The app icon (`--iconset`, used by build.sh for AppIcon.icns).
    static func draw(size: CGFloat) {
        let bounds = NSRect(x: 0, y: 0, width: size, height: size)
        if let img = artwork {
            img.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                     hints: [.interpolation: NSImageInterpolation.high])
            return
        }
        let r = NSRect(x: size * 0.08, y: size * 0.08, width: size * 0.84, height: size * 0.84)
        Aqua.orb(r, .blue)
        Aqua.symbol("sparkle.magnifyingglass", in: r, color: .white, scale: 0.42)
    }

    /// The menu bar item.
    static func menuBarImage(size: CGFloat = 18) -> NSImage {
        Bitmap.render(size: size) { r in
            if let img = artwork {
                let fit = r.insetBy(dx: -size * 0.03, dy: -size * 0.03)
                img.draw(in: fit, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                         hints: [.interpolation: NSImageInterpolation.high])
            } else {
                Aqua.orb(r.insetBy(dx: 1, dy: 1), .blue, glow: false)
                Aqua.symbol("magnifyingglass", in: r.insetBy(dx: 1, dy: 1), scale: 0.5)
            }
        }
    }
}
