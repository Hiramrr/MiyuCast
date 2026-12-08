import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = SearchEngine()
    lazy var launcher = LauncherHost(engine: engine)
    private let mode: LaunchMode
    private let hotKey = HotKey()
    private var statusMenu: StatusMenu?

    init(mode: LaunchMode) {
        self.mode = mode
        super.init()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        switch mode {
        case .snapshot(let path, let query):
            Diagnostics.snapshot(engine: engine, launcher: launcher, to: path, query: query)
            return
        case .selfTest:
            Diagnostics.selfTest(engine: engine, launcher: launcher)
            return
        case .app:
            break
        }
        engine.rescan(force: true)
        Appearance.observeSystem()
        HotKey.action = { [weak self] in self?.launcher.toggle() }
        applyHotKey()
        statusMenu = StatusMenu(
            itemCount: { [weak self] in self?.engine.items.count ?? 0 },
            onOpen: { [weak self] in self?.launcher.show() },
            onReindex: { [weak self] in self?.engine.rescan(force: true) },
            onPickHotKey: { [weak self] i in
                Preferences.hotKeyPreset = i
                self?.applyHotKey()
            },
            onClearHistory: { [weak self] in self?.engine.forgetAll() })
        LoginItem.enableOnFirstRun()
        if !Preferences.welcomed {
            Preferences.welcomed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.launcher.show() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        launcher.show()
        return false
    }

    private func applyHotKey() {
        let preset = HotKey.presets[Preferences.hotKeyPreset]
        if !hotKey.register(modifiers: preset.modifiers) {
            NSLog("MiyuCast: no se pudo registrar el atajo \(preset.title)")
        }
    }
}
