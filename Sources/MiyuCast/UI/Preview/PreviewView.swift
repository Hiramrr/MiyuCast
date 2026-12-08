import AppKit

/// Small window with the file name, the picture and its size/weight, in the current theme.
final class PreviewView: NSView {
    static let titleH: CGFloat = 24
    static let footerH: CGFloat = 26
    /// Room around the picture inside the window (left/right and top+bottom).
    static let horizontalChrome: CGFloat = 28
    static let verticalChrome: CGFloat = titleH + footerH + 24

    var imageBox: NSRect {
        NSRect(x: 14, y: Self.titleH + 12, width: bounds.width - Self.horizontalChrome, height: bounds.height - Self.verticalChrome)
    }

    var title = ""
    var info = ""
    var image: NSImage?
    var failed = false
    /// White photo border width (theme previews use a thin one).
    var photoFrame: CGFloat = 4

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Appearance.theme
        let b = bounds
        let radius = theme.cornerRadius
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: b, xRadius: radius, yRadius: radius).addClip()

        theme.drawPanelHeader(NSRect(x: 0, y: 0, width: b.width, height: Self.titleH), title: title)
        theme.drawBody(NSRect(x: 0, y: Self.titleH, width: b.width, height: b.height - Self.titleH - Self.footerH))
        let box = imageBox
        if let image {
            IconCache.drawPhoto(image, in: box, frame: photoFrame)
        } else {
            let msg = failed ? "Sin vista previa" : "Cargando…"
            let a: [NSAttributedString.Key: Any] = [.font: theme.font(11), .foregroundColor: theme.palette.secondaryText]
            let s = (msg as NSString).size(withAttributes: a)
            (msg as NSString).draw(at: NSPoint(x: box.midX - s.width / 2, y: box.midY - s.height / 2), withAttributes: a)
        }
        let fr = NSRect(x: 0, y: b.height - Self.footerH, width: b.width, height: Self.footerH)
        theme.drawFooter(fr)
        theme.drawCentered(info, in: fr.offsetBy(dx: 0, dy: 1), attributes: theme.footerAttributes)
        NSGraphicsContext.restoreGraphicsState()
        theme.drawBorder(b)
    }
}
