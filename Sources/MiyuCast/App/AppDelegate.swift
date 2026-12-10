import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = SearchEngine()
    let clipboard = ClipboardStore()
    let agents = AgentMonitor()
    lazy var launcher = LauncherHost(engine: engine, clipboard: clipboard, agents: agents)
    private let mode: LaunchMode
    private let hotKey = HotKey(id: 1)
    private let clipboardHotKey = HotKey(id: 2)
    private var statusMenu: StatusMenu?
    private var settingsController: SettingsWindowController?

    init(mode: LaunchMode) {
        self.mode = mode
        super.init()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        switch mode {
        case .snapshot(let path, let query):
            Diagnostics.snapshot(engine: engine, launcher: launcher, agents: agents, to: path, query: query)
            return
        case .snapshotSettings(let path, let section):
            Diagnostics.snapshotSettings(engine: engine, clipboard: clipboard, agents: agents, to: path, section: section)
            return
        case .selfTest:
            Diagnostics.selfTest(engine: engine, launcher: launcher)
            return
        case .app:
            break
        }
        engine.onOpenSettings = { [weak self] in self?.showSettings() }
        engine.rescan()
        agents.refresh()
        clipboard.applyPreferences()
        NotificationCenter.default.addObserver(forName: Preferences.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.agents.refresh()
        }
        if Appearance.savedSettings.theme.usesBundledFonts {
            WorkQueues.catalog.async { BundledFonts.prewarm() }
        }
        Appearance.observeSystem()
        hotKey.onPress = { [weak self] in self?.launcher.toggle() }
        clipboardHotKey.onPress = { [weak self] in self?.launcher.toggleClipboard() }
        applyHotKey()
        applyClipboardHotKey()
        statusMenu = StatusMenu(
            itemCount: { [weak self] in self?.engine.items.count ?? 0 },
            onOpen: { [weak self] in self?.launcher.show() },
            onOpenClipboard: { [weak self] in self?.launcher.showClipboard() },
            onOpenAgents: { [weak self] in self?.launcher.showAgents() },
            onOpenApps: { [weak self] in self?.launcher.showApps() },
            onOpenSettings: { [weak self] in self?.showSettings() },
            onReindex: { [weak self] in self?.engine.rescan(force: true) },
            onPickHotKey: { [weak self] i in
                Preferences.hotKeyPreset = i
                self?.applyHotKey()
            },
            onPickClipboardHotKey: { [weak self] i in
                Preferences.clipboardHotKeyPreset = i
                self?.applyClipboardHotKey()
            },
            onClearHistory: { [weak self] in self?.engine.forgetAll() },
            onClearClipboard: { [weak self] in
                guard let clipboard = self?.clipboard else { return }
                LauncherController.confirmClearClipboard(clipboard)
            })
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

    func showSettings(section: SettingsSection? = nil) {
        if let existing = settingsController {
            existing.show(section: section)
            return
        }
        let ctx = SettingsContext(
            engine: engine,
            clipboard: clipboard,
            agents: agents,
            onOpenLauncher: { [weak self] in self?.launcher.show() },
            onOpenClipboard: { [weak self] in self?.launcher.showClipboard() },
            onOpenAgents: { [weak self] in self?.launcher.showAgents() },
            onPickHotKey: { [weak self] i in
                Preferences.hotKeyPreset = i
                self?.applyHotKey()
            },
            onPickClipboardHotKey: { [weak self] i in
                Preferences.clipboardHotKeyPreset = i
                self?.applyClipboardHotKey()
            },
            onReindex: { [weak self] in self?.engine.rescan(force: true) },
            onClearHistory: { [weak self] in self?.engine.forgetAll() },
            onClearClipboard: { [weak self] in
                guard let clipboard = self?.clipboard else { return }
                LauncherController.confirmClearClipboard(clipboard)
            }
        )
        let ctrl = SettingsWindowController(context: ctx, initialSection: section ?? .general)
        ctrl.onClose = { [weak self] in
            self?.settingsController = nil
        }
        settingsController = ctrl
        ctrl.show(section: section)
    }

    private func applyHotKey() {
        let preset = HotKey.presets[Preferences.hotKeyPreset]
        if !hotKey.register(preset: preset) {
            NSLog("MiyuCast: no se pudo registrar el atajo \(preset.title)")
        }
    }

    private func applyClipboardHotKey() {
        let preset = HotKey.clipboardPresets[Preferences.clipboardHotKeyPreset]
        if !clipboardHotKey.register(preset: preset) {
            NSLog("MiyuCast: no se pudo registrar el atajo del portapapeles \(preset.title)")
        }
    }
}
