import AppKit
import ImageIO
import MiyuCore
import os
import QuickLookThumbnailing

/// Icons are rendered once into small 32pt bitmaps; the original multi-resolution
/// NSImages from NSWorkspace are dropped immediately to keep memory low.
final class IconCache {
    static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()
    private var pending = Set<String>()
    private var activeRequests: [String: QLThumbnailGenerator.Request] = [:]
    private let generation = OSAllocatedUnfairLock(initialState: 0)
    private let queue = WorkQueues.icons
    private var notifyScheduled = false
    var onLoad: (() -> Void)?

    init() { cache.countLimit = 160 }

    private func currentGeneration() -> Int { generation.withLock { $0 } }

    private func scheduleNotify() {
        guard !notifyScheduled else { return }
        notifyScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.notifyScheduled = false
            self.onLoad?()
        }
    }

    /// `selected`: the icon sits on the selected row. One-color agent logos then take the
    /// selected text color, so a white logo doesn't vanish on a light selection pill.
    func image(for spec: IconSpec, size: CGFloat = 32, selected: Bool = false) -> NSImage? {
        let key: NSString
        switch spec {
        case .orb: key = (Appearance.theme.cacheKey + "|" + spec.cacheKey) as NSString
        case .agentProvider:
            key = (Appearance.theme.cacheKey + "|" + spec.cacheKey + (selected ? "|sel" : "")) as NSString
        case .logo(let name) where ServiceLogo.monochrome.contains(name):
            key = (Appearance.theme.cacheKey + "|" + spec.cacheKey + (selected ? "|sel" : "") + "@\(Int(size))") as NSString
        default: key = (size == 32 ? spec.cacheKey : spec.cacheKey + "@\(Int(size))") as NSString
        }
        if let img = cache.object(forKey: key) { return img }
        let gen = currentGeneration()
        switch spec {
        case .orb(let sym, let color):
            // Command icons are drawn by the theme (also for off-screen theme previews).
            let theme = Appearance.theme
            let img = Bitmap.render(size: size) { r in theme.drawCommandIcon(symbol: sym, color: color, in: r) }
            cache.setObject(img, forKey: key)
            return img
        case .agentProvider(let provider, let status):
            let palette = Appearance.theme.palette
            let ink = selected ? palette.selectedText : palette.text
            let img = Bitmap.render(size: size) { r in AgentIcon.draw(provider: provider, status: status, ink: ink, in: r) }
            cache.setObject(img, forKey: key)
            return img
        case .logo(let name):
            let palette = Appearance.theme.palette
            let ink = selected ? palette.selectedText : palette.text
            let img = Bitmap.render(size: size) { r in ServiceLogo.draw(name, ink: ink, in: r) }
            cache.setObject(img, forKey: key)
            return img
        case .file(let path):
            let keyStr = key as String
            guard pending.insert(keyStr).inserted else { return nil }
            queue.async {
                guard self.currentGeneration() == gen else { return }
                let img = autoreleasepool { () -> NSImage in
                    let icon = NSWorkspace.shared.icon(forFile: path)
                    return Bitmap.render(size: size) { r in
                        icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                    }
                }
                DispatchQueue.main.async {
                    guard self.currentGeneration() == gen else { return }
                    self.cache.setObject(img, forKey: key)
                    self.pending.remove(keyStr)
                    self.scheduleNotify()
                }
            }
            return nil
        case .imageFile(let path):
            let keyStr = key as String
            guard pending.insert(keyStr).inserted else { return nil }
            queue.async {
                guard self.currentGeneration() == gen else { return }
                let img = autoreleasepool { () -> NSImage? in
                    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
                    let opts: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: Int(size * 2),
                    ]
                    guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
                    let nsImg = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                    return Bitmap.render(size: size) { r in
                        PhotoFrame.draw(nsImg, in: r.insetBy(dx: 2, dy: 2), frame: 1.5, fill: true)
                    }
                }
                DispatchQueue.main.async {
                    guard self.currentGeneration() == gen else { return }
                    if let img { self.cache.setObject(img, forKey: key) }
                    self.pending.remove(keyStr)
                    self.scheduleNotify()
                }
            }
            return nil
        case .thumbnail(let path):
            let keyStr = key as String
            guard pending.insert(keyStr).inserted else { return nil }
            // Thumbnails are generated by the Quick Look service in its own process. The request
            // is sent from `queue` so the service works at .userInitiated, not at the main
            // thread's .userInteractive (XPC carries the caller's QoS).
            let req = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: CGSize(width: size * 2, height: size * 2),
                                                   scale: 2, representationTypes: [.icon, .thumbnail])
            activeRequests[keyStr] = req
            queue.async {
                guard self.currentGeneration() == gen else { return }
                QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
                    self.queue.async { self.thumbnailLoaded(rep, path: path, key: key, keyStr: keyStr, size: size, gen: gen) }
                }
            }
            return nil
        }
    }

    /// Renders a Quick Look result (or the file icon if there is none) into the cache. On `queue`.
    private func thumbnailLoaded(_ rep: QLThumbnailRepresentation?, path: String, key: NSString, keyStr: String, size: CGFloat, gen: Int) {
        guard currentGeneration() == gen else { return }
        let img = autoreleasepool { () -> NSImage in
            guard let rep else {
                let icon = NSWorkspace.shared.icon(forFile: path)
                return Bitmap.render(size: size) { r in
                    icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            }
            let isPhoto = rep.type == .thumbnail
            let src = rep.nsImage
            return Bitmap.render(size: size) { r in
                if isPhoto { PhotoFrame.draw(src, in: r.insetBy(dx: 2, dy: 2), frame: 1.5, fill: true) }
                else { src.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
            }
        }
        DispatchQueue.main.async {
            guard self.currentGeneration() == gen else { return }
            self.cache.setObject(img, forKey: key)
            self.pending.remove(keyStr)
            self.activeRequests.removeValue(forKey: keyStr)
            self.scheduleNotify()
        }
    }

    /// Cancels in-flight icon and Quick Look thumbnail requests (e.g. when the launcher hides).
    func cancelPending() {
        generation.withLock { $0 += 1 }
        for req in activeRequests.values {
            QLThumbnailGenerator.shared.cancel(req)
        }
        activeRequests.removeAll(keepingCapacity: false)
        pending.removeAll(keepingCapacity: false)
    }

    func purge() {
        cancelPending()
        cache.removeAllObjects()
    }
}
