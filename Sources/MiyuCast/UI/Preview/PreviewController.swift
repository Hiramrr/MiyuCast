import AppKit
import ImageIO
import QuickLookThumbnailing

/// Side preview next to the launcher: the selected image, PDF or video (made by Quick Look,
/// out of process, at display size; only the current one is kept in memory), or how the
/// launcher would look with the selected theme.
final class PreviewController {
    static let size = NSSize(width: 300, height: 330)
    private var size = PreviewController.size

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
        view.photoFrame = 4
        resize(to: Self.size)
        view.needsDisplay = true
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)

        let scale = host.backingScaleFactor
        let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: view.imageBox.size,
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

    /// Shows a ready-made picture (theme previews), sized to the free space beside `host`.
    func show(image: NSImage, title: String, info: String, maxWidth: CGFloat, beside host: NSWindow, topY: CGFloat) {
        generation += 1
        currentPath = nil
        let screen = host.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let free = max(screen.maxX - host.frame.maxX, host.frame.minX - screen.minX) - 24
        let w = max(Self.size.width, min(maxWidth, free))
        let boxW = w - PreviewView.horizontalChrome
        let boxH = (boxW * image.size.height / max(1, image.size.width)).rounded()
        resize(to: NSSize(width: w, height: boxH + PreviewView.verticalChrome))
        view.title = title
        view.info = info
        view.image = image
        view.failed = false
        view.photoFrame = 1
        view.needsDisplay = true
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
    }

    private func resize(to s: NSSize) {
        guard s != size else { return }
        size = s
        panel.setContentSize(s)
        view.frame = NSRect(origin: .zero, size: s)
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
        if x + size.width > screen.maxX { x = hf.minX - 12 - size.width }
        panel.setFrameOrigin(NSPoint(x: x, y: topY - size.height))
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
