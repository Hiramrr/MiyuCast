import AppKit

/// `--iconset <dir>`: renders the app icon at every size `iconutil` needs.
enum Iconset {
    static func write(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for s in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let img = Bitmap.render(size: CGFloat(s), scale: CGFloat(scale)) { _ in AppIcon.draw(size: CGFloat(s)) }
                guard let rep = img.representations.first as? NSBitmapImageRep,
                      let png = rep.representation(using: .png, properties: [:]) else { continue }
                let name = scale == 1 ? "icon_\(s)x\(s).png" : "icon_\(s)x\(s)@2x.png"
                try? png.write(to: URL(fileURLWithPath: dir + "/" + name))
            }
        }
    }
}
