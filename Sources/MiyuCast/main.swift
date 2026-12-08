import AppKit
import ServiceManagement

func memoryFootprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let engine = SearchEngine()
    private var launcherRef: LauncherController?
    private var releaseTimer: Timer?

    /// The window is created on demand and destroyed after a while hidden, so an idle
    /// MiyuCast holds no window surfaces at all. Re-creating it takes a few milliseconds.
    var controller: LauncherController {
        releaseTimer?.invalidate()
        if let c = launcherRef { return c }
        let c = LauncherController(engine: engine)
        c.onHide = { [weak self] in self?.scheduleRelease() }
        launcherRef = c
        return c
    }

    private func scheduleRelease(after seconds: TimeInterval = 20) {
        releaseTimer?.invalidate()
        releaseTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.releaseLauncher()
        }
    }

    func releaseLauncher() {
        guard let c = launcherRef, !c.isVisible else { return }
        c.panel.close()
        launcherRef = nil
        IconCache.shared.purge()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { malloc_zone_pressure_relief(nil, 0) }
    }
    let hotKey = HotKey()
    var statusItem: NSStatusItem?
    private let memItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let hotkeyMenu = NSMenu()
    private let loginItem = NSMenuItem(title: "Abrir al iniciar sesión", action: #selector(toggleLogin), keyEquivalent: "")

    var presetIndex: Int {
        get { min(UserDefaults.standard.integer(forKey: "hotkeyPreset"), HotKey.presets.count - 1) }
        set { UserDefaults.standard.set(newValue, forKey: "hotkeyPreset") }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 {
            snapshot(to: args[i + 1], query: args.count > i + 2 ? args[i + 2] : "")
            return
        }
        if args.contains("--selftest") { selfTest(); return }
        engine.rescan(force: true)
        HotKey.action = { [weak self] in
            guard let self else { return }
            if let c = self.launcherRef, c.isVisible { c.hide() } else { self.controller.show() }
        }
        applyHotKey()
        setupStatusItem()
        // First run from /Applications: start at login automatically (it replaces Raycast/Spotlight).
        if !UserDefaults.standard.bool(forKey: "loginConfigured"), Bundle.main.bundlePath.hasPrefix("/Applications/") {
            UserDefaults.standard.set(true, forKey: "loginConfigured")
            try? SMAppService.mainApp.register()
        }
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.controller.show() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller.show()
        return false
    }

    private func applyHotKey() {
        if !hotKey.register(modifiers: HotKey.presets[presetIndex].modifiers) {
            NSLog("MiyuCast: no se pudo registrar el atajo \(HotKey.presets[presetIndex].title)")
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = IconCache.shared.render(size: 18) { r in
            Aqua.orb(r.insetBy(dx: 1, dy: 1), .blue, glow: false)
            Aqua.symbol("magnifyingglass", in: r.insetBy(dx: 1, dy: 1), scale: 0.5)
        }
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Abrir MiyuCast", action: #selector(showLauncher), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let hk = NSMenuItem(title: "Atajo", action: nil, keyEquivalent: "")
        for (i, p) in HotKey.presets.enumerated() {
            let mi = NSMenuItem(title: p.title, action: #selector(pickHotkey(_:)), keyEquivalent: "")
            mi.tag = i
            mi.target = self
            hotkeyMenu.addItem(mi)
        }
        hk.submenu = hotkeyMenu
        menu.addItem(hk)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(withTitle: "Reindexar apps", action: #selector(reindex), keyEquivalent: "").target = self
        menu.addItem(.separator())
        memItem.isEnabled = false
        menu.addItem(memItem)
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        memItem.title = String(format: "Memoria: %.1f MB · %d elementos", memoryFootprintMB(), engine.items.count)
        for mi in hotkeyMenu.items { mi.state = mi.tag == presetIndex ? .on : .off }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func showLauncher() { controller.show() }
    @objc private func reindex() { engine.rescan(force: true) }

    @objc private func pickHotkey(_ sender: NSMenuItem) {
        presetIndex = sender.tag
        applyHotKey()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "No se pudo cambiar el inicio automático"
            a.informativeText = "Mueve MiyuCast.app a /Applications e inténtalo de nuevo.\n\n\(error.localizedDescription)"
            a.runModal()
        }
    }

    /// Simulates a session (show, type several queries, hide) and prints memory use.
    private func selfTest() {
        engine.rescanSync()
        let tc = DispatchTime.now().uptimeNanoseconds
        controller.keepOpenOnResign = true
        print(String(format: "crear ventana: %.1f ms", Double(DispatchTime.now().uptimeNanoseconds - tc) / 1e6))
        let envQ = ProcessInfo.processInfo.environment["MIYU_Q"]?.components(separatedBy: ",")
        let queries = envQ ?? ["s", "sa", "saf", "package swift", "term", "notas", "12*7", "musica", "ajustes", "pdf", "readme", "chrome"]
        var i = 0
        print(String(format: "inicio: %.1f MB", memoryFootprintMB()))
        controller.show()
        func step() {
            if i < queries.count {
                controller.setQuery(queries[i]); i += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: step)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    print(String(format: "ventana abierta tras %d búsquedas (estable): %.1f MB", queries.count, memoryFootprintMB()))
                    self.controller.hide()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        print(String(format: "oculta (primeros 20 s): %.1f MB", memoryFootprintMB()))
                        self.releaseLauncher()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                            print(String(format: "en reposo (ventana liberada): %.1f MB", memoryFootprintMB()))
                            let t = DispatchTime.now().uptimeNanoseconds
                            self.controller.show()
                            print(String(format: "reabrir desde cero: %.1f ms", Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6))
                            exit(0)
                        }
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: step)
    }

    /// Renders the launcher to a PNG without showing it (used to preview the design).
    private func snapshot(to path: String, query: String) {
        engine.rescanSync()
        controller.keepOpenOnResign = true
        controller.setQuery(query)
        controller.panel.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        controller.panel.orderFrontRegardless()
        // Let async icon loads and the Spotlight query land.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            let v = self.controller.root
            let f = self.controller.field
            f.currentEditor()?.selectedRange = NSRange(location: (f.stringValue as NSString).length, length: 0)
            v.display()
            guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { exit(1) }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            let pv = self.controller.preview
            if pv.isVisible, let prep = pv.view.bitmapImageRepForCachingDisplay(in: pv.view.bounds) {
                pv.view.cacheDisplay(in: pv.view.bounds, to: prep)
                try? prep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path + "-preview.png"))
            }
            print(String(format: "snapshot ok · footprint %.1f MB", memoryFootprintMB()))
            exit(0)
        }
    }
}

// MARK: - Entry point

let args = CommandLine.arguments
if args.contains("--bench-core") {
    CoreBench.run()
    exit(0)
}
if args.contains("--bench") {
    Bench.run()
    exit(0)
}
if let i = args.firstIndex(of: "--iconset"), args.count > i + 1 {
    Bench.makeIconset(args[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
