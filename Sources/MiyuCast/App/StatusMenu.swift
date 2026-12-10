import AppKit

/// The magnifier in the menu bar: open, change the hotkey, start at login, reindex, quit.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let memItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let hotKeyMenu = NSMenu()
    private let clipboardHotKeyMenu = NSMenu()
    private let appearance = AppearanceMenu()
    private let loginItem = NSMenuItem(title: "Abrir al encender la computadora", action: #selector(toggleLogin), keyEquivalent: "")
    private let itemCount: () -> Int
    private let onOpen: () -> Void
    private let onOpenClipboard: () -> Void
    private let onOpenAgents: () -> Void
    private let onOpenApps: () -> Void
    private let onOpenSettings: () -> Void
    private let onReindex: () -> Void
    private let onPickHotKey: (Int) -> Void
    private let onPickClipboardHotKey: (Int) -> Void
    private let onClearHistory: () -> Void
    private let onClearClipboard: () -> Void

    init(itemCount: @escaping () -> Int,
         onOpen: @escaping () -> Void,
         onOpenClipboard: @escaping () -> Void,
         onOpenAgents: @escaping () -> Void,
         onOpenApps: @escaping () -> Void,
         onOpenSettings: @escaping () -> Void,
         onReindex: @escaping () -> Void,
         onPickHotKey: @escaping (Int) -> Void,
         onPickClipboardHotKey: @escaping (Int) -> Void,
         onClearHistory: @escaping () -> Void,
         onClearClipboard: @escaping () -> Void) {
        self.onClearHistory = onClearHistory
        self.onClearClipboard = onClearClipboard
        self.itemCount = itemCount
        self.onOpen = onOpen
        self.onOpenClipboard = onOpenClipboard
        self.onOpenAgents = onOpenAgents
        self.onOpenApps = onOpenApps
        self.onOpenSettings = onOpenSettings
        self.onReindex = onReindex
        self.onPickHotKey = onPickHotKey
        self.onPickClipboardHotKey = onPickClipboardHotKey
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        statusItem.button?.image = AppIcon.menuBarImage()
        statusItem.menu = buildMenu()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Abrir MiyuCast", action: #selector(open), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Todas las apps", action: #selector(openApps), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Historial del portapapeles", action: #selector(openClipboard), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Agentes de T3 Code", action: #selector(openAgents), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Configuración…", action: #selector(openSettings), keyEquivalent: ",").target = self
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
        let chk = NSMenuItem(title: "Atajo del portapapeles", action: nil, keyEquivalent: "")
        for (i, p) in HotKey.clipboardPresets.enumerated() {
            let mi = NSMenuItem(title: p.title, action: #selector(pickClipboardHotKey(_:)), keyEquivalent: "")
            mi.tag = i
            mi.target = self
            clipboardHotKeyMenu.addItem(mi)
        }
        chk.submenu = clipboardHotKeyMenu
        menu.addItem(chk)
        menu.addItem(appearance.item)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(withTitle: "Reindexar apps", action: #selector(reindex), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Borrar historial…", action: #selector(clearHistory), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Vaciar portapapeles…", action: #selector(clearClipboard), keyEquivalent: "").target = self
        menu.addItem(.separator())
        memItem.isEnabled = false
        menu.addItem(memItem)
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        appearance.refresh()
        memItem.title = String(format: "Memoria: %.1f MB · %d elementos", Memory.footprintMB(), itemCount())
        for mi in hotKeyMenu.items { mi.state = mi.tag == Preferences.hotKeyPreset ? .on : .off }
        for mi in clipboardHotKeyMenu.items { mi.state = mi.tag == Preferences.clipboardHotKeyPreset ? .on : .off }
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }

    @objc private func open() { onOpen() }
    @objc private func openClipboard() { onOpenClipboard() }
    @objc private func openAgents() { onOpenAgents() }
    @objc private func openApps() { onOpenApps() }
    @objc private func openSettings() { onOpenSettings() }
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
    @objc private func clearClipboard() { onClearClipboard() }
    @objc private func pickHotKey(_ sender: NSMenuItem) { onPickHotKey(sender.tag) }
    @objc private func pickClipboardHotKey(_ sender: NSMenuItem) { onPickClipboardHotKey(sender.tag) }

    @objc private func toggleLogin() {
        do {
            try LoginItem.toggle()
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "No se pudo cambiar el inicio automático"
            a.informativeText = "Mueve MiyuCast.app a /Applications e inténtalo de nuevo.\n\n\(error.localizedDescription)"
            a.runModal()
        }
    }
}
