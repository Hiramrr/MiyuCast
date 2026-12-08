import Foundation
import ServiceManagement

/// Every setting MiyuCast stores in UserDefaults (frecency keeps its own keys).
enum Preferences {
    private static var defaults: UserDefaults { .standard }

    static var hotKeyPreset: Int {
        get { min(max(0, defaults.integer(forKey: "hotkeyPreset")), HotKey.presets.count - 1) }
        set { defaults.set(newValue, forKey: "hotkeyPreset") }
    }

    /// Set once the app has turned on "open at login" by itself.
    static var loginConfigured: Bool {
        get { defaults.bool(forKey: "loginConfigured") }
        set { defaults.set(newValue, forKey: "loginConfigured") }
    }

    static var theme: ThemeID {
        get { defaults.string(forKey: "theme").flatMap(ThemeID.init) ?? .aqua }
        set { defaults.set(newValue.rawValue, forKey: "theme") }
    }

    static var accent: AccentChoice {
        get { defaults.string(forKey: "accent").flatMap(AccentChoice.init) ?? .system }
        set { defaults.set(newValue.rawValue, forKey: "accent") }
    }

    static var density: Density {
        get { defaults.string(forKey: "density").flatMap(Density.init) ?? .comfortable }
        set { defaults.set(newValue.rawValue, forKey: "density") }
    }

    static var visibleRows: Int {
        get { let n = defaults.integer(forKey: "visibleRows"); return Appearance.visibleRowOptions.contains(n) ? n : 8 }
        set { defaults.set(newValue, forKey: "visibleRows") }
    }

    /// Set after the launcher was shown once on first run.
    static var welcomed: Bool {
        get { defaults.bool(forKey: "welcomed") }
        set { defaults.set(newValue, forKey: "welcomed") }
    }
}

/// "Open at login", through SMAppService.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func toggle() throws {
        if isEnabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
    }

    /// First run from /Applications: start at login automatically (it replaces Raycast/Spotlight).
    static func enableOnFirstRun() {
        guard !Preferences.loginConfigured, Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        Preferences.loginConfigured = true
        try? SMAppService.mainApp.register()
    }
}
