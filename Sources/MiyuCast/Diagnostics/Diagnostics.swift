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
    static func snapshot(engine: SearchEngine, launcher: LauncherHost, to path: String, query: String) {
        Appearance.allowsBlur = false   // blur cannot be captured; draw the solid background
        LauncherPanel.acceptsKeyboard = false
        engine.rescanSync()
        let controller = launcher.controller
        controller.keepOpenOnResign = true
        controller.panel.makeFirstResponder(controller.field)   // field editor, without taking key focus
        controller.setQuery(query)
        controller.panel.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        controller.panel.orderFrontRegardless()
        controller.updatePreview()   // the side preview needs the window on screen
        // Let async icon loads and the Spotlight query land.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            let f = controller.field
            f.currentEditor()?.selectedRange = NSRange(location: (f.stringValue as NSString).length, length: 0)
            controller.root.display()
            guard writePNG(of: controller.root, to: path) else { exit(1) }
            if controller.preview.isVisible { _ = writePNG(of: controller.preview.view, to: path + "-preview.png") }
            print(String(format: "snapshot ok · footprint %.1f MB", Memory.footprintMB()))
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

/// `--iconset <dir>`: renders the app icon at every size `iconutil` needs.
enum Iconset {
    static func write(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for s in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let img = IconCache.shared.render(size: CGFloat(s), scale: CGFloat(scale)) { _ in Aqua.drawAppIcon(size: CGFloat(s)) }
                guard let rep = img.representations.first as? NSBitmapImageRep,
                      let png = rep.representation(using: .png, properties: [:]) else { continue }
                let name = scale == 1 ? "icon_\(s)x\(s).png" : "icon_\(s)x\(s)@2x.png"
                try? png.write(to: URL(fileURLWithPath: dir + "/" + name))
            }
        }
    }
}
