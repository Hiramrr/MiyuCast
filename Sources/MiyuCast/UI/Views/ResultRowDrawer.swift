import AppKit
import MiyuCore

/// Draws one result row: icon, title (with the matched letters), subtitle, ⌘N shortcut and kind
/// badge. Built once per draw pass, so the theme's text attributes are fetched once, not per row.
struct ResultRowDrawer {
    private struct TextStyle {
        let title: [NSAttributedString.Key: Any]
        let match: [NSAttributedString.Key: Any]
        let subtitle: [NSAttributedString.Key: Any]
        let shortcut: [NSAttributedString.Key: Any]

        init(_ theme: ThemeRenderer, titleSize: CGFloat, subtitleSize: CGFloat, selected: Bool) {
            title = theme.titleAttributes(size: titleSize, selected: selected).merging([.paragraphStyle: ResultRowDrawer.truncating]) { $1 }
            match = theme.matchAttributes(size: titleSize, selected: selected)
            subtitle = theme.subtitleAttributes(size: subtitleSize, selected: selected).merging([.paragraphStyle: ResultRowDrawer.truncating]) { $1 }
            shortcut = theme.shortcutAttributes(selected: selected)
        }
    }

    private static let truncating: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byTruncatingTail
        return p
    }()
    private static let shortcuts: [NSString] = (1...9).map { "⌘\($0)" as NSString }
    private static let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]

    private let theme: ThemeRenderer
    private let compact: Bool
    private let normal: TextStyle
    private let selected: TextStyle

    init(theme: ThemeRenderer, compact: Bool) {
        self.theme = theme
        self.compact = compact
        let titleSize: CGFloat = compact ? 13 : 14
        let subtitleSize: CGFloat = compact ? 11 : 10.5
        normal = TextStyle(theme, titleSize: titleSize, subtitleSize: subtitleSize, selected: false)
        selected = TextStyle(theme, titleSize: titleSize, subtitleSize: subtitleSize, selected: true)
    }

    /// `visualIndex` is the row's place on screen (rows 0…8 show ⌘1…⌘9; with `skipsFirstShortcut`
    /// row 0 shows none, since ⌘1 opens the app grid). `statusColor`, when
    /// set, replaces the running dot with a semantic status dot (agent state…).
    func draw(_ item: Item, highlight: Set<Int>, selected sel: Bool, isRunning: Bool = false,
              statusColor: NSColor? = nil, visualIndex: Int, skipsFirstShortcut: Bool = false, in r: NSRect) {
        let style = sel ? selected : normal
        let iconSize: CGFloat = compact ? 22 : 32
        let iconRect = NSRect(x: r.minX + (compact ? 13 : 15), y: r.minY + ((r.height - iconSize) / 2).rounded(.down),
                              width: iconSize, height: iconSize)
        if let img = IconCache.shared.image(for: item.icon, selected: sel) {
            img.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }

        // Right side: shortcut + kind badge + status dot (agents) or running dot (open apps).
        var right = r.maxX - 16
        if visualIndex < Self.shortcuts.count, !(skipsFirstShortcut && visualIndex == 0) {
            let sc = Self.shortcuts[visualIndex]
            let s = sc.size(withAttributes: style.shortcut)
            sc.draw(at: NSPoint(x: right - s.width, y: r.midY - s.height / 2), withAttributes: style.shortcut)
            right -= s.width + 10
        }
        right -= theme.drawBadge(item.badgeOverride ?? item.kind.label, rightX: right, midY: r.midY, selected: sel)
        if let statusColor {
            right -= 5
            right -= theme.drawStatusDot(color: statusColor, rightX: right, midY: r.midY, selected: sel)
        } else if isRunning {
            right -= 5
            right -= theme.drawRunningDot(rightX: right, midY: r.midY, selected: sel)
        }
        right -= 10

        let textX = iconRect.maxX + (compact ? 10 : 12)
        let textW = right - textX
        let title = Title(item.title, highlight: highlight, style: style)
        let subtitle = item.subtitle as NSString

        if compact {
            // Title and subtitle on one line, the subtitle only if there is room for it.
            let ts = title.size
            let tw = min(ceil(ts.width) + 1, textW)
            title.draw(in: NSRect(x: textX, y: r.midY - ts.height / 2, width: tw, height: ts.height + 1))
            let sx = textX + tw + 10
            if right - sx > 40 {
                let sh = subtitle.size(withAttributes: style.subtitle).height
                subtitle.draw(with: NSRect(x: sx, y: r.midY - sh / 2 + 1, width: right - sx, height: sh + 1),
                              options: Self.options, attributes: style.subtitle)
            }
        } else {
            title.draw(in: NSRect(x: textX, y: r.minY + 6, width: textW, height: 19))
            subtitle.draw(with: NSRect(x: textX, y: r.minY + 25, width: textW, height: 15), options: Self.options, attributes: style.subtitle)
        }
    }

    /// A plain title is drawn straight from the string; only titles with matched letters pay for
    /// an attributed string.
    private struct Title {
        private let plain: NSString
        private let attributes: [NSAttributedString.Key: Any]
        private let rich: NSAttributedString?

        init(_ text: String, highlight: Set<Int>, style: TextStyle) {
            plain = text as NSString
            attributes = style.title
            rich = highlight.isEmpty ? nil : Self.highlighted(text, highlight, style)
        }

        var size: NSSize { rich?.size() ?? plain.size(withAttributes: attributes) }

        func draw(in rect: NSRect) {
            if let rich {
                rich.draw(with: rect, options: ResultRowDrawer.options)
            } else {
                plain.draw(with: rect, options: ResultRowDrawer.options, attributes: attributes)
            }
        }

        /// `highlight` holds character (not UTF-16) offsets into `text`.
        private static func highlighted(_ text: String, _ highlight: Set<Int>, _ style: TextStyle) -> NSAttributedString {
            let s = NSMutableAttributedString(string: text, attributes: style.title)
            var ci = 0
            var idx = text.startIndex
            while idx < text.endIndex {
                let next = text.index(after: idx)
                if highlight.contains(ci) { s.addAttributes(style.match, range: NSRange(idx..<next, in: text)) }
                ci += 1
                idx = next
            }
            return s
        }
    }
}
