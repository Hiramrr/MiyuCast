import AppKit

/// `--selftest` and `--snapshot`: drive the real launcher without a user.
enum Diagnostics {
    static func ms(since t0: UInt64) -> Double { Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6 }

    /// Simulates a session (show, type several queries, hide) and prints memory use.
    /// Queries can be overridden with MIYU_Q="a,b,c".
    static func selfTest(engine: SearchEngine, launcher: LauncherHost) {
        LauncherPanel.acceptsKeyboard = false
        engine.rescanSync()
        let tc = DispatchTime.now().uptimeNanoseconds
        let controller = launcher.controller
        controller.keepOpenOnResign = true
        print(String(format: "crear ventana: %.1f ms", ms(since: tc)))
        let envQ = ProcessInfo.processInfo.environment["MIYU_Q"]?.components(separatedBy: ",")
        let queries = envQ ?? ["s", "sa", "saf", "package swift", "term", "notas", "12*7", "musica", "ajustes", "pdf", "readme", "chrome"]
        print(String(format: "inicio: %.1f MB", Memory.footprintMB()))
        controller.show()

        func after(_ s: TimeInterval, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }
        func type(_ i: Int) {
            guard i < queries.count else { return finish() }
            controller.setQuery(queries[i])
            after(0.35) { type(i + 1) }
        }
        func finish() {
            after(3) {
                print(String(format: "ventana abierta tras %d búsquedas (estable): %.1f MB", queries.count, Memory.footprintMB()))
                controller.hide()
                after(3) {
                    print(String(format: "oculta (primeros 20 s): %.1f MB", Memory.footprintMB()))
                    launcher.release()
                    after(4) {
                        print(String(format: "en reposo (ventana liberada): %.1f MB", Memory.footprintMB()))
                        let t = DispatchTime.now().uptimeNanoseconds
                        launcher.show()
                        print(String(format: "reabrir desde cero: %.1f ms", ms(since: t)))
                        exit(0)
                    }
                }
            }
        }
        after(0.3) { type(0) }
    }

    /// Renders the launcher (and the side preview, if shown) to PNG without showing it on screen.
    static func snapshot(engine: SearchEngine, launcher: LauncherHost, agents: AgentMonitor, to path: String, query: String) {
        Appearance.allowsBlur = false   // blur cannot be captured; draw the solid background
        LauncherPanel.acceptsKeyboard = false
        engine.rescanSync()
        agents.refreshSync()
        let controller = launcher.controller
        controller.keepOpenOnResign = true
        controller.refreshRunningApps()
        controller.panel.makeFirstResponder(controller.field)   // field editor, without taking key focus
        // "@apps …": the app grid, filtered by the rest of the text.
        if query == "@apps" || query.hasPrefix("@apps ") {
            controller.showApps(present: false)
            controller.setQuery(String(query.dropFirst(5)).trimmingCharacters(in: .whitespaces))
        } else {
            controller.setQuery(query)
        }
        controller.panel.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        controller.panel.orderFrontRegardless()
        controller.updatePreview()   // the side preview needs the window on screen
        // Let async icon loads and the Spotlight query land (and "!imagen …" / "!wiki …" come back
        // from the web, up to 15 s).
        func whenSettled(_ waited: TimeInterval = 0, _ f: @escaping () -> Void) {
            let busy = controller.search.searchingWeb != nil && waited < 15
            DispatchQueue.main.asyncAfter(deadline: .now() + (busy ? 0.25 : 1.2)) {
                if busy { whenSettled(waited + 0.25, f) } else { f() }
            }
        }
        whenSettled {
            controller.updatePreview()
            let f = controller.field
            f.currentEditor()?.selectedRange = NSRange(location: (f.stringValue as NSString).length, length: 0)
            controller.root.display()
            guard writePNG(of: controller.root, to: path) else { exit(1) }
            if let p = controller.preview, p.isVisible { _ = writePNG(of: p.view, to: path + "-preview.png") }
            print(String(format: "snapshot ok · footprint %.1f MB", Memory.footprintMB()))
            exit(0)
        }
    }

    /// Renders the high-density Settings window to PNG without showing it on screen.
    static func snapshotSettings(engine: SearchEngine, clipboard: ClipboardStore, agents: AgentMonitor, to path: String, section rawSection: String) {
        Appearance.allowsBlur = false
        LauncherPanel.acceptsKeyboard = false
        engine.rescanSync()
        agents.refreshSync()
        let section = SettingsSection(rawValue: rawSection) ?? .files
        let ctx = SettingsContext(
            engine: engine,
            clipboard: clipboard,
            agents: agents,
            onOpenLauncher: {},
            onOpenClipboard: {},
            onOpenAgents: {},
            onPickHotKey: { _ in },
            onPickClipboardHotKey: { _ in },
            onReindex: {},
            onClearHistory: {},
            onClearClipboard: {}
        )
        let ctrl = SettingsWindowController(context: ctx, initialSection: section)
        ctrl.prepareForSnapshot(section: section)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            ctrl.root.display()
            guard writePNG(of: ctrl.root, to: path) else { exit(1) }
            print(String(format: "settings snapshot ok (%@) · footprint %.1f MB", section.rawValue, Memory.footprintMB()))
            exit(0)
        }
    }

    private static func writePNG(of view: NSView, to path: String) -> Bool {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: URL(fileURLWithPath: path))) != nil
    }
}
