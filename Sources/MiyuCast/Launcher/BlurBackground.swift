import AppKit

/// Behind-window blur for the themes that use it. The view is created only the first time a
/// blurred theme is shown, and sized to the painted part of the window.
final class BlurBackground {
    private var view: NSVisualEffectView?

    /// Shows the blur `theme` asks for under `content`, or hides it.
    func configure(for theme: ThemeRenderer, in container: NSView, below content: NSView) {
        guard let material = theme.blurMaterial, theme.usesBlur else {
            view?.isHidden = true
            return
        }
        let v = view ?? {
            let v = NSVisualEffectView()
            v.blendingMode = .behindWindow
            v.state = .active
            container.addSubview(v, positioned: .below, relativeTo: content)
            view = v
            return v
        }()
        v.material = material
        v.appearance = theme.appearance
        v.maskImage = Self.roundedMask(radius: theme.cornerRadius)
        v.isHidden = false
    }

    /// The container is not flipped: the painted top part of height `height` starts at `windowHeight - height`.
    func fit(height: CGFloat, width: CGFloat, windowHeight: CGFloat) {
        view?.frame = NSRect(x: 0, y: windowHeight - height, width: width, height: height)
    }

    private static var maskCache: [CGFloat: NSImage] = [:]

    /// Stretchable rounded-rect mask.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        if let cached = maskCache[radius] { return cached }
        let edge = radius * 2 + 1
        let img = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { r in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        img.resizingMode = .stretch
        maskCache[radius] = img
        return img
    }
}
