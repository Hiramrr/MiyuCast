import AppKit
import MiyuCore

/// Icon of an agent thread: the provider's real logo (the same artwork T3 Code shows), drawn
/// bare with no tile, plus a small status badge in its lower-right corner. Drawn into a flipped
/// bitmap by `IconCache`, once per theme × provider × status. Logos live in Resources/ProviderLogos.
enum AgentIcon {
    /// `ink`: the theme's text color, for one-color logos (OpenAI) that must read on any list.
    static func draw(provider: String, status: AgentStatus, ink: NSColor, in r: NSRect) {
        let style = Style(provider)
        if let logo = Logos.image(style.logo) {
            let box = r.insetBy(dx: r.width * style.inset, dy: r.height * style.inset)
            if style.tinted {
                drawTinted(logo, color: ink, in: box)
            } else {
                logo.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                          hints: [.interpolation: NSImageInterpolation.high])
            }
        }
        drawBadge(status, in: r)
    }

    /// Fills the logo's shape with `color` (the logo file is a white silhouette).
    private static func drawTinted(_ logo: NSImage, color: NSColor, in box: NSRect) {
        let mask = Bitmap.render(width: box.width, height: box.height) { b in
            logo.draw(in: b, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                      hints: [.interpolation: NSImageInterpolation.high])
            color.setFill()
            b.fill(using: .sourceAtop)
        }
        mask.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// Logo file per provider, and how far it is inset so all marks look the same size.
    /// Providers T3 Code has no artwork for show T3 Code's own icon.
    private struct Style {
        let logo: String
        let inset: CGFloat
        let tinted: Bool

        init(_ provider: String) {
            switch provider.lowercased() {
            case "claudeagent", "claude", "anthropic": logo = "claude"; inset = 0.1; tinted = false
            case "codex", "openai": logo = "openai"; inset = 0.1; tinted = true
            case "antigravity": logo = "antigravity"; inset = 0.06; tinted = false
            case "gemini": logo = "gemini"; inset = -0.12; tinted = false
            default: logo = "t3code"; inset = 0.04; tinted = false
            }
        }
    }

    private enum Logos {
        private static var cache: [String: NSImage] = [:]

        static func image(_ name: String) -> NSImage? {
            if let img = cache[name] { return img }
            guard let url = directory?.appendingPathComponent(name + ".png"),
                  let img = NSImage(contentsOf: url) else { return nil }
            cache[name] = img
            return img
        }

        /// Inside the app: Contents/Resources/ProviderLogos. Run from `.build`: the source tree.
        private static let directory: URL? = {
            let fm = FileManager.default
            if let r = Bundle.main.resourceURL?.appendingPathComponent("ProviderLogos"), fm.fileExists(atPath: r.path) { return r }
            let src = URL(fileURLWithPath: #filePath)   // …/Sources/MiyuCast/UI/Icons/AgentIcon.swift
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Resources/ProviderLogos")
            return fm.fileExists(atPath: src.path) ? src : nil
        }()
    }

    // MARK: - Status badge

    /// A flat dot in the status color (the same hues as the row's status dot) with a white glyph
    /// drawn as geometry, so it sits exactly in the middle at any size.
    private static func drawBadge(_ status: AgentStatus, in r: NSRect) {
        let color: UInt32
        switch status {
        case .needsAttention: color = 0xFF9F0A
        case .working: color = 0x0A84FF
        case .failed: color = 0xFF453A
        case .completedUnread: color = 0x30D158
        case .completed: return
        }
        let d = (r.width * 0.4).rounded()
        let b = NSRect(x: r.maxX - d, y: r.maxY - d, width: d, height: d)

        // Transparent ring around the badge so it reads on any list background.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(ovalIn: b.insetBy(dx: -1.5, dy: -1.5)).fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(hex: color).setFill()
        NSBezierPath(ovalIn: b).fill()

        // Glyph coordinates are fractions of the badge, y pointing down (flipped bitmap).
        func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: b.minX + x * d, y: b.minY + y * d) }
        func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
            let c = p(x, y), rr = radius * d
            NSBezierPath(ovalIn: NSRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)).fill()
        }
        let stroke = NSBezierPath()
        stroke.lineWidth = d * 0.15
        stroke.lineCapStyle = .round
        stroke.lineJoinStyle = .round
        NSColor.white.setFill()
        NSColor.white.setStroke()

        switch status {
        case .needsAttention:
            stroke.move(to: p(0.5, 0.27)); stroke.line(to: p(0.5, 0.55))
            stroke.stroke()
            dot(0.5, 0.74, 0.085)
        case .working:
            for x in [0.29, 0.5, 0.71] as [CGFloat] { dot(x, 0.5, 0.08) }
        case .failed:
            stroke.move(to: p(0.34, 0.34)); stroke.line(to: p(0.66, 0.66))
            stroke.move(to: p(0.66, 0.34)); stroke.line(to: p(0.34, 0.66))
            stroke.stroke()
        case .completedUnread:
            stroke.move(to: p(0.3, 0.52)); stroke.line(to: p(0.44, 0.66)); stroke.line(to: p(0.71, 0.37))
            stroke.stroke()
        case .completed:
            break
        }
    }
}
