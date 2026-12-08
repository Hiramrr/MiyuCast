import AppKit

/// Aqua window with the title, the picture and its size/weight.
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
