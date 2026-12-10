import AppKit
import ImageIO
import MiyuCore
import os
import QuickLookThumbnailing

/// Side preview next to the launcher when the selected result is an image, PDF or video. The
/// picture is made by Quick Look (out of process) at display size; only the current one is
/// kept in memory.
final class PreviewController {
    static let size = NSSize(width: 300, height: 330)
    private var size = PreviewController.size

    private let panel: NSPanel
    let view = PreviewView(frame: NSRect(origin: .zero, size: PreviewController.size))
    private var currentKey: String?
    private let generation = OSAllocatedUnfairLock(initialState: 0)
    private var activeRequest: QLThumbnailGenerator.Request?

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
        // Images & vector
        "png", "jpg", "jpeg", "gif", "heic", "heif", "webp", "tif", "tiff", "bmp", "svg", "ico", "icns", "psd",
        "raw", "cr2", "nef", "arw", "dng",
        // Video & PDF
        "pdf", "mov", "mp4", "m4v", "avi", "mkv",
        // Documents & code (rendered out-of-process by Quick Look)
        "md", "markdown", "txt", "rtf", "rtfd", "csv",
        "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key",
        "json", "xml", "yaml", "yml", "toml", "html", "css", "swift", "rs", "py", "js", "ts", "tsx", "jsx", "c", "h", "cpp", "sh", "zsh",
    ]

    static func canPreview(_ path: String) -> Bool {
        previewExts.contains((path as NSString).pathExtension.lowercased())
    }

    func show(path: String, beside host: NSWindow, topY: CGFloat) {
        let key = "file:" + path
        guard key != currentKey || !panel.isVisible else { return }
        cancelPending()
        currentKey = key
        view.hideAgent()
        panel.ignoresMouseEvents = true
        let gen = generation.withLock { $0 += 1; return $0 }
        view.title = (path as NSString).lastPathComponent
        view.image = nil
        view.textContent = nil
        view.colorSwatch = nil
        view.info = ""
        view.failed = false
        view.photoFrame = 4
        resize(to: Self.size)
        view.needsDisplay = true
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)

        let scale = host.backingScaleFactor
        let boxSize = view.imageBox.size
        let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: boxSize,
                                               scale: scale, representationTypes: [.thumbnail])
        activeRequest = req
        WorkQueues.preview.async { [weak self] in
            guard let self, self.generation.withLock({ $0 == gen }) else { return }
            QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
                WorkQueues.preview.async {
                    guard let self, self.generation.withLock({ $0 == gen }) else { return }
                    let info = Self.describe(path)
                    DispatchQueue.main.async {
                        guard self.generation.withLock({ $0 == gen }) else { return }
                        self.activeRequest = nil
                        self.view.image = rep?.nsImage
                        self.view.info = info
                        self.view.failed = rep == nil
                        self.view.needsDisplay = true
                    }
                }
            }
        }
    }

    /// Previews a local image file directly via ImageIO (used for clipboard images).
    func showImageFile(path: String, title: String, info: String, beside host: NSWindow, topY: CGFloat) {
        let key = "clip-img:" + path
        guard key != currentKey || !panel.isVisible else { return }
        cancelPending()
        currentKey = key
        view.hideAgent()
        panel.ignoresMouseEvents = true
        let gen = generation.withLock { $0 += 1; return $0 }
        view.title = title
        view.image = nil
        view.textContent = nil
        view.colorSwatch = nil
        view.info = info
        view.failed = false
        view.photoFrame = 4
        resize(to: Self.size)
        view.needsDisplay = true
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)

        let scale = host.backingScaleFactor
        let boxSize = view.imageBox.size
        let maxPx = Int(max(boxSize.width, boxSize.height) * max(1, scale))
        WorkQueues.preview.async { [weak self] in
            guard let self, self.generation.withLock({ $0 == gen }) else { return }
            let img = Self.loadDownsampledImage(path: path, maxPixels: maxPx)
            DispatchQueue.main.async {
                guard self.generation.withLock({ $0 == gen }) else { return }
                self.view.image = img
                self.view.failed = img == nil
                self.view.needsDisplay = true
            }
        }
    }

    /// Previews copied clipboard text (or a hex color swatch) beside the launcher.
    func showText(_ text: String, key: String, title: String, info: String, beside host: NSWindow, topY: CGFloat) {
        let fullKey = "clip-txt:" + key
        guard fullKey != currentKey || !panel.isVisible else { return }
        cancelPending()
        currentKey = fullKey
        view.hideAgent()
        panel.ignoresMouseEvents = true
        generation.withLock { $0 += 1 }
        view.title = title
        view.image = nil
        view.textContent = text
        view.colorSwatch = Self.parseHexColor(text)
        view.info = info
        view.failed = false
        resize(to: Self.size)
        view.needsDisplay = true
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
    }

    func showAgent(_ thread: AgentThread, beside host: NSWindow, topY: CGFloat) {
        cancelPending()
        generation.withLock { $0 += 1 }
        currentKey = "agent:" + thread.id
        view.image = nil
        view.textContent = nil
        view.colorSwatch = nil
        let screen = host.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? host.frame
        let availableWidth = max(host.frame.minX - screen.minX, screen.maxX - host.frame.maxX) - 24
        let availableHeight = topY > screen.minY ? topY - screen.minY - 16 : screen.height - 32
        resize(to: NSSize(width: min(360, max(280, availableWidth)),
                          height: min(500, max(280, availableHeight))))
        panel.appearance = Appearance.theme.appearance
        panel.ignoresMouseEvents = false
        view.showAgent(thread)
        place(beside: host, topY: topY)
        if panel.parent == nil { host.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
    }

    private func cancelPending() {
        if let prev = activeRequest {
            QLThumbnailGenerator.shared.cancel(prev)
            activeRequest = nil
        }
    }

    private static func loadDownsampledImage(path: String, maxPixels: Int) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixels),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    private static func parseHexColor(_ raw: String) -> NSColor? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("#") else { return nil }
        let hex = String(s.dropFirst())
        if hex.count == 6, let val = UInt32(hex, radix: 16) {
            return NSColor(hex: val)
        }
        if hex.count == 3, let val = UInt32(hex, radix: 16) {
            let r = ((val >> 8) & 0xF) * 17
            let g = ((val >> 4) & 0xF) * 17
            let b = (val & 0xF) * 17
            return NSColor(hex: (r << 16) | (g << 8) | b)
        }
        return nil
    }

    private func resize(to s: NSSize) {
        guard s != size else { return }
        size = s
        panel.setContentSize(s)
        view.frame = NSRect(origin: .zero, size: s)
    }

    var isVisible: Bool { panel.isVisible }

    func hide() {
        generation.withLock { $0 += 1 }
        cancelPending()
        currentKey = nil
        view.image = nil
        view.textContent = nil
        view.colorSwatch = nil
        view.hideAgent()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    func close() {
        hide()
        panel.close()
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
