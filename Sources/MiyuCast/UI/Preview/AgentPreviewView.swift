import AppKit
import MiyuCore

/// A fixed identity header above a scrollable thread summary, drawn with the current theme's
/// type, status dot and section headers. The window chrome around it (title bar, body, footer)
/// is drawn by `PreviewView`.
final class AgentPreviewView: NSView {
    private final class DocumentView: NSView {
        override var isFlipped: Bool { true }
    }

    /// A section label drawn the way the theme draws the launcher's ("AGENTES · T3 CODE").
    final class SectionHeaderView: NSView {
        let title: String
        private let theme: ThemeRenderer
        private let isFirst: Bool

        init(title: String, theme: ThemeRenderer, isFirst: Bool, frame: NSRect) {
            self.title = title
            self.theme = theme
            self.isFirst = isFirst
            super.init(frame: frame)
            setAccessibilityElement(true)
            setAccessibilityRole(.staticText)
            setAccessibilityLabel(title)
        }

        required init?(coder: NSCoder) { fatalError() }

        override var isFlipped: Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            theme.drawSectionHeader(title, in: bounds, isFirst: isFirst)
        }
    }

    private let scroll = NSScrollView()
    private let document = DocumentView()
    private var thread: AgentThread?
    private var theme = Appearance.theme
    private var time = ""
    private var headerBottom: CGFloat = 0
    private var statusMidY: CGFloat = 0
    private var renderedSize = NSSize.zero
    private var secondaryInk: NSColor {
        Palettes.contrastingMatch(theme.palette.secondaryText, on: theme.palette.solidBackground)
    }

    private static let margin: CGFloat = 16

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = document
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ thread: AgentThread) {
        let time = thread.relativeTime(now: Date())
        guard self.thread != thread || theme !== Appearance.theme || self.time != time || renderedSize != bounds.size else { return }
        let resetScroll = self.thread?.id != thread.id
        self.thread = thread
        self.time = time
        theme = Appearance.theme
        scroll.appearance = theme.appearance
        rebuild(resetScroll: resetScroll)
    }

    override func layout() {
        super.layout()
        if renderedSize != bounds.size { rebuild(resetScroll: false) }
    }

    private func rebuild(resetScroll: Bool) {
        guard let thread else { return }
        renderedSize = bounds.size
        let offset = resetScroll ? NSPoint.zero : scroll.contentView.bounds.origin
        subviews.filter { $0 !== scroll }.forEach { $0.removeFromSuperview() }
        document.subviews.forEach { $0.removeFromSuperview() }
        let m = Self.margin

        // Identity: agent logo, the task title, then its status and age.
        let titleHeight = text(thread.title, x: 60, y: 14, width: bounds.width - 60 - m,
                               size: 15, bold: true, glow: true, maxLines: 2, in: self)
        let statusY = max(52, 14 + titleHeight + 8)
        let status = thread.pendingDetail.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? thread.status.badgeLabel
        let statusHeight = text(status, x: 32, y: statusY, width: bounds.width - 140, size: 12,
                                bold: true, color: statusColor, singleLine: true, in: self)
        statusMidY = statusY + statusHeight / 2
        let timestamp = textField(time, size: 11, color: secondaryInk)
        timestamp.alignment = .right
        timestamp.frame = NSRect(x: bounds.width - 104 - m, y: statusY + 1, width: 104, height: 16)
        addSubview(timestamp)
        headerBottom = statusY + statusHeight + 10

        scroll.frame = NSRect(x: 0, y: headerBottom, width: bounds.width, height: max(0, bounds.height - headerBottom))
        let width = scroll.contentSize.width
        let textWidth = width - 2 * m
        var y: CGFloat = 4
        var first = true
        func section(_ title: String) {
            let header = SectionHeaderView(title: title, theme: theme, isFirst: first,
                                           frame: NSRect(x: 0, y: y, width: width, height: Metrics.sectionHeaderH))
            document.addSubview(header)
            first = false
            y += Metrics.sectionHeaderH + 4
        }

        let reply = thread.lastAssistantMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let reply, !reply.isEmpty {
            section(thread.status == .working ? "Ahora" : thread.status == .needsAttention ? "Solicitud del agente" : "Respuesta")
            y += text(reply, x: m, y: y, width: textWidth, size: 13.5, markdown: true, in: document) + 16
        }

        if !thread.planSteps.isEmpty {
            let done = thread.planSteps.filter(\.isCompleted).count
            section("Plan · \(done) de \(thread.planSteps.count)")
            let current = Palettes.contrastingMatch(theme.palette.match, on: theme.palette.solidBackground)
            for step in thread.planSteps {
                let icon = step.isCompleted ? "checkmark.circle.fill" : step.isInProgress ? "arrow.right.circle.fill" : "circle"
                symbol(icon, x: m, y: y + 1, color: step.isInProgress ? current : secondaryInk, in: document)
                let height = text(step.text, x: m + 24, y: y, width: textWidth - 24, size: 13,
                                  bold: step.isInProgress, color: step.isCompleted ? secondaryInk : nil,
                                  markdown: true, in: document)
                y += max(20, height) + 6
            }
            y += 10
        }

        if let prompt = thread.lastUserPrompt?.trimmingCharacters(in: .whitespacesAndNewlines), !prompt.isEmpty {
            section("Tu petición")
            y += text(prompt, x: m, y: y, width: textWidth, size: 13, color: secondaryInk, in: document) + 16
        } else if reply?.isEmpty != false && thread.planSteps.isEmpty {
            section("Actividad")
            y += text("Todavía no hay mensajes para mostrar.", x: m, y: y, width: textWidth,
                      size: 13, color: secondaryInk, in: document) + 16
        }

        document.setFrameSize(NSSize(width: width, height: max(scroll.contentSize.height, y)))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: min(offset.y, max(0, document.frame.height - scroll.contentSize.height))))
        scroll.reflectScrolledClipView(scroll.contentView)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let thread else { return }
        AgentIcon.draw(provider: thread.provider, status: .completed, ink: theme.palette.text,
                       in: NSRect(x: 14, y: 13, width: 34, height: 34))
        let dotRight = Self.margin + 4 + ThemeRenderer.statusDotSize / 2
        _ = theme.drawStatusDot(color: statusColor, rightX: dotRight, midY: statusMidY, selected: false)
        theme.palette.separator.setFill()
        NSRect(x: 0, y: headerBottom - 1, width: bounds.width, height: 1).fill()
    }

    private var statusColor: NSColor {
        let base = thread?.status == .completed ? theme.palette.secondaryText : AgentMonitor.statusColor(for: thread?.status ?? .completed)
        return Palettes.contrastingMatch(base, on: theme.palette.solidBackground)
    }

    private func symbol(_ name: String, x: CGFloat, y: CGFloat, color: NSColor, in parent: NSView) {
        let image = NSImageView(frame: NSRect(x: x, y: y, width: 16, height: 16))
        image.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image.contentTintColor = color
        parent.addSubview(image)
    }

    private func textField(_ string: String, size: CGFloat, color: NSColor) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: string)
        field.font = theme.font(size)
        field.textColor = color
        return field
    }

    /// Adds a label and returns its height. `glow` borrows the theme's title shadow (Terminal's phosphor).
    @discardableResult
    private func text(_ string: String, x: CGFloat, y: CGFloat, width: CGFloat, size: CGFloat,
                      bold: Bool = false, color: NSColor? = nil, glow: Bool = false, singleLine: Bool = false,
                      maxLines: Int = 0, markdown: Bool = false, in parent: NSView) -> CGFloat {
        let ink = color ?? theme.palette.text
        let field = textField(string, size: size, color: ink)
        let font = theme.font(size, bold: bold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = singleLine ? 0 : 3.5
        paragraph.paragraphSpacing = singleLine ? 0 : 6
        paragraph.lineBreakMode = singleLine ? .byTruncatingMiddle : .byWordWrapping
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .paragraphStyle: paragraph]
        if glow, let shadow = theme.titleAttributes(size: size, selected: false)[.shadow] { attributes[.shadow] = shadow }
        var attributed = NSAttributedString(string: string, attributes: attributes)
        if markdown, let parsed = try? AttributedString(markdown: string, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            let styled = NSMutableAttributedString(attributedString: NSAttributedString(parsed))
            let fullRange = NSRange(location: 0, length: styled.length)
            styled.addAttributes(attributes, range: fullRange)
            styled.removeAttribute(.link, range: fullRange)
            styled.enumerateAttribute(.inlinePresentationIntent, in: fullRange) { value, range, _ in
                guard let raw = value as? NSNumber else { return }
                let intent = InlinePresentationIntent(rawValue: raw.uintValue)
                if intent.contains(.code) {
                    styled.addAttribute(.font, value: theme.codeFont(size), range: range)
                } else if intent.contains(.stronglyEmphasized) {
                    styled.addAttribute(.font, value: theme.font(size, bold: true), range: range)
                }
            }
            attributed = styled
        }
        field.attributedStringValue = attributed
        field.maximumNumberOfLines = singleLine ? 1 : maxLines
        let measured = attributed.boundingRect(with: NSSize(width: max(1, width - 4), height: .greatestFiniteMagnitude),
                                               options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        let lineHeight = ceil(font.ascender - font.descender) + 4
        let cap = singleLine ? lineHeight : maxLines > 0 ? CGFloat(maxLines) * lineHeight : CGFloat.greatestFiniteMagnitude
        let height = min(cap, ceil(measured) + 4)
        field.frame = NSRect(x: x, y: y, width: width, height: height)
        parent.addSubview(field)
        return height
    }
}
