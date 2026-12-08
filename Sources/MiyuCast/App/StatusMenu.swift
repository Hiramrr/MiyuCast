import AppKit

/// The magnifier in the menu bar: open, change the hotkey, start at login, reindex, quit.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let memItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let hotKeyMenu = NSMenu()
    private let loginItem = NSMenuItem(title: "Abrir al iniciar sesión", action: #selector(toggleLogin), keyEquivalent: "")
    private let itemCount: () -> Int
    private let onOpen: () -> Void
    private let onReindex: () -> Void
    private let onPickHotKey: (Int) -> Void
    private let onClearHistory: () -> Void

    init(itemCount: @escaping () -> Int, onOpen: @escaping () -> Void, onReindex: @escaping () -> Void,
         onPickHotKey: @escaping (Int) -> Void, onClearHistory: @escaping () -> Void) {
        self.onClearHistory = onClearHistory
        self.itemCount = itemCount
        self.onOpen = onOpen
        self.onReindex = onReindex
        self.onPickHotKey = onPickHotKey
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        statusItem.button?.image = IconCache.shared.render(size: 18) { r in
            Aqua.orb(r.insetBy(dx: 1, dy: 1), .blue, glow: false)
            Aqua.symbol("magnifyingglass", in: r.insetBy(dx: 1, dy: 1), scale: 0.5)
        }
        statusItem.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Abrir MiyuCast", action: #selector(open), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let hk = NSMenuItem(title: "Atajo", action: nil, keyEquivalent: "")
        for (i, p) in HotKey.presets.enumerated() {
            let mi = NSMenuItem(title: p.title, action: #selector(pickHotKey(_:)), keyEquivalent: "")
            mi.tag = i
            mi.target = self
            hotKeyMenu.addItem(mi)
        }
        hk.submenu = hotKeyMenu
        menu.addItem(hk)
        menu.addItem(appearanceItem())
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(withTitle: "Reindexar apps", action: #selector(reindex), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Borrar historial…", action: #selector(clearHistory), keyEquivalent: "").target = self
        menu.addItem(.separator())
        memItem.isEnabled = false
        menu.addItem(memItem)
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    // MARK: - Appearance

    private let themeMenu = NSMenu()
    private let accentMenu = NSMenu()
    private let densityMenu = NSMenu()
    private let rowsMenu = NSMenu()

    private func appearanceItem() -> NSMenuItem {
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
        group("Tema", themeMenu, ThemeID.allCases.map { ($0.name, $0.rawValue, nil) }, #selector(pickTheme(_:)))
        group("Color de acento", accentMenu, AccentChoice.allCases.map { ($0.name, $0.rawValue, Self.swatch($0)) }, #selector(pickAccent(_:)))
        group("Densidad", densityMenu, Density.allCases.map { ($0.name, $0.rawValue, nil) }, #selector(pickDensity(_:)))
        group("Resultados visibles", rowsMenu, Appearance.visibleRowOptions.map { ("\($0)", $0, nil) }, #selector(pickRows(_:)))
        root.submenu = sub
        return root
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

    private func refreshAppearanceStates() {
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

    func menuWillOpen(_ menu: NSMenu) {
        refreshAppearanceStates()
        memItem.title = String(format: "Memoria: %.1f MB · %d elementos", Memory.footprintMB(), itemCount())
        for mi in hotKeyMenu.items { mi.state = mi.tag == Preferences.hotKeyPreset ? .on : .off }
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }

    @objc private func open() { onOpen() }
    @objc private func reindex() { onReindex() }

    @objc private func clearHistory() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "¿Borrar todo el historial?"
        a.informativeText = "MiyuCast olvidará lo que más usas, los archivos y búsquedas recordados y lo que aprendió de lo que tecleas. Para quitar solo una cosa, selecciónala con el lanzador vacío y pulsa ⌘⌫ (o clic derecho)."
        a.addButton(withTitle: "Borrar")
        a.addButton(withTitle: "Cancelar")
        a.buttons.first?.hasDestructiveAction = true
        if a.runModal() == .alertFirstButtonReturn { onClearHistory() }
    }
    @objc private func pickHotKey(_ sender: NSMenuItem) { onPickHotKey(sender.tag) }

    @objc private func toggleLogin() {
        do {
            try LoginItem.toggle()
        } catch {
            let a = NSAlert()
            a.messageText = "No se pudo cambiar el inicio automático"
            a.informativeText = "Mueve MiyuCast.app a /Applications e inténtalo de nuevo.\n\n\(error.localizedDescription)"
            a.runModal()
        }
    }
}
