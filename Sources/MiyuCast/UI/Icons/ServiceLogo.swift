import AppKit

/// Official logos of the web services behind the "!" commands (Google, Wikipedia, YouTube…),
/// from Resources/ServiceLogos. Drawn by `IconCache` for `IconSpec.logo`.
enum ServiceLogo {
    /// One-color marks (GitHub's octocat) take the text color so they show on dark themes too.
    static let monochrome: Set<String> = ["github"]

    private static var cache: [String: NSImage] = [:]

    static func image(_ name: String) -> NSImage? {
        if let img = cache[name] { return img }
        guard let url = directory?.appendingPathComponent(name + ".png"),
              let img = NSImage(contentsOf: url) else { return nil }
        cache[name] = img
        return img
    }

    /// The logo fit in `r`, with a little margin so round and square marks look the same size.
    static func draw(_ name: String, ink: NSColor, in r: NSRect) {
        guard let img = image(name) else { return }
        let box = r.insetBy(dx: r.width * 0.08, dy: r.height * 0.08)
        let s = img.size
        guard s.width > 0, s.height > 0 else { return }
        let k = min(box.width / s.width, box.height / s.height)
        let fit = NSRect(x: box.midX - s.width * k / 2, y: box.midY - s.height * k / 2, width: s.width * k, height: s.height * k)
        img.draw(in: fit, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                 hints: [.interpolation: NSImageInterpolation.high])
        if monochrome.contains(name) {
            ink.set()
            fit.fill(using: .sourceIn)
        }
    }

    /// Inside the app: Contents/Resources/ServiceLogos. Run from `.build`: the source tree.
    private static let directory: URL? = {
        let fm = FileManager.default
        if let r = Bundle.main.resourceURL?.appendingPathComponent("ServiceLogos"), fm.fileExists(atPath: r.path) { return r }
        let src = URL(fileURLWithPath: #filePath)   // …/Sources/MiyuCast/UI/Icons/ServiceLogo.swift
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/ServiceLogos")
        return fm.fileExists(atPath: src.path) ? src : nil
    }()
}
