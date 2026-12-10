import AppKit

/// Fonts shipped in Resources/Fonts (Katagami Sans and Mono, SIL OFL 1.1). They are registered
/// for this process only, the first time a theme asks for them.
enum BundledFonts {
    private static let registered: Bool = {
        guard let dir = directory,
              let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                .filter({ $0.pathExtension == "woff2" || $0.pathExtension == "otf" || $0.pathExtension == "ttf" }),
              !urls.isEmpty else { return false }
        for url in urls { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        return true
    }()

    /// Inside the app: Contents/Resources/Fonts. Run from `.build` (snapshots, benches): the source tree.
    private static var directory: URL? {
        let fm = FileManager.default
        if let r = Bundle.main.resourceURL?.appendingPathComponent("Fonts"), fm.fileExists(atPath: r.path) { return r }
        let src = URL(fileURLWithPath: #filePath)   // …/Sources/MiyuCast/UI/Drawing/BundledFonts.swift
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Fonts")
        return fm.fileExists(atPath: src.path) ? src : nil
    }

    /// Registers bundled fonts off the main thread so the first hotkey open does not stall.
    static func prewarm() { _ = registered }

    private static var cache: [String: NSFont] = [:]

    /// `name` is a PostScript name such as "KatagamiSans-Medium". nil when the font is missing.
    static func font(_ name: String, size: CGFloat) -> NSFont? {
        let key = "\(name)#\(Int((size * 10).rounded()))"
        if let f = cache[key] { return f }
        _ = registered
        guard let f = NSFont(name: name, size: size) else { return nil }
        cache[key] = f
        return f
    }
}
