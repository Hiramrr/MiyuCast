import AppKit
import MiyuCore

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
    var textContent: String?
    var colorSwatch: NSColor?
    var failed = false
    /// White photo border width (theme previews use a thin one).
    var photoFrame: CGFloat = 4
    private var agentView: AgentPreviewView?

    func showAgent(_ thread: AgentThread) {
        title = [thread.providerDisplayName, thread.modelDisplayName].compactMap { $0 }.joined(separator: " · ")
        info = Self.location(of: thread)
        let agent = agentView ?? {
            let agent = AgentPreviewView(frame: agentFrame)
            agent.autoresizingMask = [.width, .height]
            addSubview(agent)
            agentView = agent
            return agent
        }()
        agent.frame = agentFrame
        agent.isHidden = false
        agent.show(thread)
        needsDisplay = true
    }

    func hideAgent() {
        agentView?.isHidden = true
        needsDisplay = true
    }

    /// Between the theme's title bar and footer, like a file preview.
    private var agentFrame: NSRect {
        NSRect(x: 0, y: Self.titleH, width: bounds.width, height: max(0, bounds.height - Self.titleH - Self.footerH))
    }

    /// "~/Proyectos/MiyuCast · main", or the project name when the workspace is unknown.
    private static func location(of thread: AgentThread) -> String {
        let place = thread.workspaceRoot.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? thread.projectTitle
        return [place, thread.branch].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Appearance.theme
        let b = bounds
        let radius = theme.cornerRadius
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: b, xRadius: radius, yRadius: radius).addClip()

        // The side panel has no blur view behind it, so its base must be opaque.
        theme.palette.solidBackground.setFill()
        b.fill()
        theme.drawPanelHeader(NSRect(x: 0, y: 0, width: b.width, height: Self.titleH), title: title)
        theme.drawBody(NSRect(x: 0, y: Self.titleH, width: b.width, height: b.height - Self.titleH - Self.footerH))
        let box = imageBox
        if let agentView, !agentView.isHidden {
            // The agent view draws its own content on top of the theme's body.
        } else if let image {
            PhotoFrame.draw(image, in: box, frame: photoFrame)
        } else if let swatch = colorSwatch, let textContent {
            drawColorPreview(swatch, label: textContent, in: box, theme: theme)
        } else if let textContent {
            drawTextPreview(textContent, in: box, theme: theme)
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

    private func drawTextPreview(_ text: String, in box: NSRect, theme: ThemeRenderer) {
        let card = NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8)
        theme.palette.keycapFill.withAlphaComponent(0.55).setFill()
        card.fill()
        theme.palette.separator.setStroke()
        card.lineWidth = 1
        card.stroke()

        let textRect = box.insetBy(dx: 10, dy: 10)
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byWordWrapping
        para.lineSpacing = 2.5
        let attrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(12),
            .foregroundColor: theme.palette.text,
            .paragraphStyle: para,
        ]
        let clipped = text.count > 2000 ? String(text.prefix(2000)) + "…" : text
        (clipped as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
    }

    private func drawColorPreview(_ color: NSColor, label: String, in box: NSRect, theme: ThemeRenderer) {
        let swatchH = box.height - 44
        let swatchRect = NSRect(x: box.minX, y: box.minY, width: box.width, height: swatchH)
        let path = NSBezierPath(roundedRect: swatchRect, xRadius: 10, yRadius: 10)
        color.setFill()
        path.fill()
        theme.palette.border.setStroke()
        path.lineWidth = 1
        path.stroke()

        let labelRect = NSRect(x: box.minX, y: swatchRect.maxY + 8, width: box.width, height: 32)
        theme.drawCentered(label.trimmingCharacters(in: .whitespacesAndNewlines),
                           in: labelRect,
                           attributes: [.font: theme.font(15, bold: true), .foregroundColor: theme.palette.text])
    }
}
