import AppKit

/// The "Apariencia" submenu of the menu bar item: theme, accent color, density and visible rows.
final class AppearanceMenu: NSObject {
    private let themeMenu = NSMenu()
    private let accentMenu = NSMenu()
    private let densityMenu = NSMenu()
    private let rowsMenu = NSMenu()

    /// The "Apariencia" item, with its submenus.
    private(set) lazy var item: NSMenuItem = {
        let root = NSMenuItem(title: "Apariencia", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        func group(_ title: String, _ menu: NSMenu, _ entries: [(String, Any, NSImage?)], _ action: Selector) {
            for (name, value, image) in entries {
                let mi = NSMenuItem(title: name, action: action, keyEquivalent: "")
                mi.representedObject = value
                mi.image = image
                mi.target = self
                menu.addItem(mi)
            }
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = menu
            sub.addItem(item)
        }
        buildThemeMenu()
        let themeItem = NSMenuItem(title: "Tema", action: nil, keyEquivalent: "")
        themeItem.submenu = themeMenu
        sub.addItem(themeItem)
        group("Color de acento", accentMenu, AccentChoice.allCases.map { ($0.name, $0.rawValue, Self.swatch($0)) }, #selector(pickAccent(_:)))
        group("Densidad", densityMenu, Density.allCases.map { ($0.name, $0.rawValue, nil) }, #selector(pickDensity(_:)))
        group("Resultados visibles", rowsMenu, Appearance.visibleRowOptions.map { ("\($0)", $0, nil) }, #selector(pickRows(_:)))
        root.submenu = sub
        return root
    }()

    private func buildThemeMenu() {
        for (idx, section) in ThemeID.Group.allCases.enumerated() {
            if idx > 0 { themeMenu.addItem(.separator()) }
            if #available(macOS 14.0, *) {
                themeMenu.addItem(.sectionHeader(title: section.title))
            } else {
                let header = NSMenuItem(title: section.title, action: nil, keyEquivalent: "")
                header.isEnabled = false
                themeMenu.addItem(header)
            }
            for id in ThemeID.allCases where id.group == section {
                let mi = NSMenuItem(title: id.name, action: #selector(pickTheme(_:)), keyEquivalent: "")
                mi.representedObject = id.rawValue
                mi.image = Self.themeSwatch(id)
                mi.target = self
                themeMenu.addItem(mi)
            }
        }
    }

    private static func themeSwatch(_ id: ThemeID) -> NSImage {
        let (bgHex, accentHex) = id.swatchHexes
        return NSImage(size: NSSize(width: 14, height: 14), flipped: false) { r in
            let pill = NSBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), xRadius: 3.5, yRadius: 3.5)
            NSColor(hex: bgHex).setFill()
            pill.fill()
            let dot = NSBezierPath(ovalIn: NSRect(x: r.midX - 2.6, y: r.midY - 2.6, width: 5.2, height: 5.2))
            NSColor(hex: accentHex).setFill()
            dot.fill()
            NSColor(white: 0.5, alpha: 0.4).setStroke()
            pill.lineWidth = 0.8
            pill.stroke()
            return true
        }
    }

    private static func swatch(_ a: AccentChoice) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            (a.color ?? .controlAccentColor).setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5)).fill()
            NSColor(white: 0, alpha: 0.25).setStroke()
            NSBezierPath(ovalIn: r.insetBy(dx: 0.5, dy: 0.5)).stroke()
            return true
        }
    }

    @objc private func pickTheme(_ sender: NSMenuItem) {
        guard let id = (sender.representedObject as? String).flatMap(ThemeID.init) else { return }
        Appearance.update { $0.theme = id }
    }

    @objc private func pickAccent(_ sender: NSMenuItem) {
        guard let a = (sender.representedObject as? String).flatMap(AccentChoice.init) else { return }
        Appearance.update { $0.accent = a }
    }

    @objc private func pickDensity(_ sender: NSMenuItem) {
        guard let d = (sender.representedObject as? String).flatMap(Density.init) else { return }
        Appearance.update { $0.density = d }
    }

    @objc private func pickRows(_ sender: NSMenuItem) {
        guard let n = sender.representedObject as? Int else { return }
        Appearance.update { $0.visibleRows = n }
    }

    /// Checks the saved choices (call when the menu opens).
    func refresh() {
        let s = Appearance.savedSettings
        for mi in themeMenu.items { mi.state = mi.representedObject as? String == s.theme.rawValue ? .on : .off }
        for mi in accentMenu.items {
            mi.state = mi.representedObject as? String == s.accent.rawValue ? .on : .off
            mi.isEnabled = s.theme.usesAccent   // Aqua and Platinum have their own colors
        }
        accentMenu.autoenablesItems = false
        for mi in densityMenu.items { mi.state = mi.representedObject as? String == s.density.rawValue ? .on : .off }
        for mi in rowsMenu.items { mi.state = mi.representedObject as? Int == s.visibleRows ? .on : .off }
    }
}
