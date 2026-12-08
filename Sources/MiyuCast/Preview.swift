import AppKit
import ImageIO
import QuickLookThumbnailing

/// Aqua-style side preview that appears next to the launcher when the selected result is an
/// image, PDF or video. The picture is produced by Quick Look (out of process) at display
/// size, and only the current one is kept in memory.
final class PreviewController {
    static let size = NSSize(width: 300, height: 330)

    private let panel: NSPanel
    let view = PreviewView(frame: NSRect(origin: .zero, size: PreviewController.size))
    private var currentPath: String?
    private var generation = 0

    init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.contentView = view
    }

    private static let previewExts: Set<String> = [
        "png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tif", "tiff", "bmp", "svg", "ico", "icns", "psd",
        "raw", "cr2", "nef", "arw", "dng", "pdf", "mov", "mp4", "m4v", "avi", "mkv",
    ]

    static func canPreview(_ path: String) -> Bool {
        previewExts.contains((path as NSString).pathExtension.lowercased())
    }

    func show(path: String, beside host: NSWindow, topY: CGFloat) {
        guard path != currentPath || !panel.isVisible else { return }
        currentPath = path
        generation += 1
        let gen = generation
        view.title = (path as NSString).lastPathComponent
        view.image = nil
        view.info = ""
        view.needsDisplay = true
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)

        let scale = host.backingScaleFactor
        let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: PreviewView.imageBox.size,
                                               scale: scale, representationTypes: [.thumbnail])
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            let info = Self.describe(path)
            DispatchQueue.main.async {
                guard let self, gen == self.generation else { return }
                self.view.image = rep?.nsImage
                self.view.info = info
                self.view.failed = rep == nil
                self.view.needsDisplay = true
            }
        }
    }

    var isVisible: Bool { panel.isVisible }

    func hide() {
        generation += 1
        currentPath = nil
        view.image = nil
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func place(beside host: NSWindow, topY: CGFloat) {
        let screen = host.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let hf = host.frame
        var x = hf.maxX + 12
        if x + Self.size.width > screen.maxX { x = hf.minX - 12 - Self.size.width }
        panel.setFrameOrigin(NSPoint(x: x, y: topY - Self.size.height))
    }

    /// "1920 × 1080 · 2,4 MB" for images, size only for the rest. Reads headers only.
    private static func describe(_ path: String) -> String {
        var parts: [String] = []
        if let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
            parts.append("\(w) × \(h)")
        }
        if let bytes = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int64 {
            parts.append(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }
}

final class PreviewView: NSView {
    static let titleH: CGFloat = 24
    static let footerH: CGFloat = 26
    static var imageBox: NSRect {
        NSRect(x: 14, y: titleH + 12, width: PreviewController.size.width - 28,
               height: PreviewController.size.height - titleH - footerH - 24)
    }

    var title = ""
    var info = ""
    var image: NSImage?
    var failed = false

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds
        let shape = NSBezierPath(roundedRect: b, xRadius: Metrics.radius, yRadius: Metrics.radius)
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()

        // Title bar
        let tb = NSRect(x: 0, y: 0, width: b.width, height: Self.titleH)
        Aqua.metal.draw(in: tb, angle: 90)
        NSColor(white: 1, alpha: 0.9).setFill(); NSRect(x: 0, y: 0, width: b.width, height: 1).fill()
        NSColor(hex: 0x8A8A8A).setFill(); NSRect(x: 0, y: Self.titleH - 1, width: b.width, height: 1).fill()
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingMiddle
        let ta: [NSAttributedString.Key: Any] = [.font: Aqua.font(11.5), .foregroundColor: NSColor(hex: 0x2B2B2B),
                                                 .shadow: Aqua.engraved(), .paragraphStyle: para]
        (title as NSString).draw(with: NSRect(x: 12, y: 5, width: b.width - 24, height: 16),
                                 options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: ta)

        // Pinstriped body with the picture
        Aqua.pinstripes(NSRect(x: 0, y: Self.titleH, width: b.width, height: b.height - Self.titleH - Self.footerH))
        let box = Self.imageBox
        if let image {
            IconCache.drawPhoto(image, in: box, frame: 4)
        } else {
            let msg = failed ? "Sin vista previa" : "Cargando…"
            let a: [NSAttributedString.Key: Any] = [.font: Aqua.font(11), .foregroundColor: NSColor(hex: 0x8A8A8A), .shadow: Aqua.engraved()]
            let s = (msg as NSString).size(withAttributes: a)
            (msg as NSString).draw(at: NSPoint(x: box.midX - s.width / 2, y: box.midY - s.height / 2), withAttributes: a)
        }

        // Footer
        let fr = NSRect(x: 0, y: b.height - Self.footerH, width: b.width, height: Self.footerH)
        Aqua.footerMetal.draw(in: fr, angle: 90)
        NSColor(hex: 0x8E8E8E).setFill(); NSRect(x: 0, y: fr.minY, width: b.width, height: 1).fill()
        NSColor(white: 1, alpha: 0.7).setFill(); NSRect(x: 0, y: fr.minY + 1, width: b.width, height: 1).fill()
        let fa: [NSAttributedString.Key: Any] = [.font: Aqua.font(10.5), .foregroundColor: NSColor(hex: 0x3D3D3D),
                                                 .shadow: Aqua.engraved(), .paragraphStyle: para]
        (info as NSString).draw(with: NSRect(x: 10, y: fr.minY + 7, width: b.width - 20, height: 15),
                                options: [.usesLineFragmentOrigin], attributes: fa)
        NSGraphicsContext.restoreGraphicsState()

        let border = NSBezierPath(roundedRect: b.insetBy(dx: 0.5, dy: 0.5), xRadius: Metrics.radius - 0.5, yRadius: Metrics.radius - 0.5)
        NSColor(white: 0.25, alpha: 0.55).setStroke()
        border.lineWidth = 1
        border.stroke()
    }
}
