import AppKit
import MiyuCore

/// Built-in commands (lock, sleep, dark mode…) and System Settings panes.
enum SystemCommands {
    static func build(reindex: @escaping () -> Void) -> [Item] {
        commands(reindex: reindex) + appearanceCommands() + settingsPanes()
    }

    /// "Tema: Terminal", "Vista compacta"…: change the look from the launcher itself; it
    /// reopens at once with the new look.
    private static func appearanceCommands() -> [Item] {
        let themes = ThemeID.allCases.map { id in
            Item(id: "theme:" + id.rawValue, title: "Tema: \(id.name)", subtitle: "Apariencia de MiyuCast", kind: .command,
                 aliases: ["tema " + id.name, "theme " + id.rawValue, "apariencia"], icon: .orb(symbol: "paintpalette.fill", color: .purple),
                 action: .run { Appearance.update(reopen: true) { $0.theme = id } })
        }
        let densities = Density.allCases.map { d in
            Item(id: "density:" + d.rawValue, title: "Vista \(d.name.lowercased())", subtitle: "Apariencia de MiyuCast · alto de las filas",
                 kind: .command, aliases: ["densidad " + d.name, d == .compact ? "compact" : "comfortable"],
                 icon: .orb(symbol: d == .compact ? "list.dash" : "list.bullet.rectangle", color: .purple),
                 action: .run { Appearance.update(reopen: true) { $0.density = d } })
        }
        return themes + densities
    }

    private static func commands(reindex: @escaping () -> Void) -> [Item] {
        func cmd(_ id: String, _ title: String, _ sub: String, _ aliases: [String], _ sym: String, _ color: OrbColor,
                 _ f: @escaping () -> Void) -> Item {
            Item(id: "cmd:" + id, title: title, subtitle: sub, kind: .command, aliases: aliases,
                 icon: .orb(symbol: sym, color: color), action: .run(f))
        }
        return [
            cmd("lock", "Bloquear pantalla", "Sistema", ["lock screen"], "lock.fill", .graphite, SystemActions.lockScreen),
            cmd("sleep", "Suspender", "Sistema", ["sleep", "dormir"], "moon.fill", .purple) {
                SystemActions.shell("/usr/bin/pmset", ["sleepnow"]) },
            cmd("displaysleep", "Apagar pantalla", "Sistema", ["display sleep", "screen off"], "display", .graphite) {
                SystemActions.shell("/usr/bin/pmset", ["displaysleepnow"]) },
            cmd("restart", "Reiniciar…", "Sistema · pide confirmación", ["restart", "reboot"], "arrow.clockwise", .orange) {
                SystemActions.appleScript("tell application \"loginwindow\" to «event aevtrrst»") },
            cmd("shutdown", "Apagar…", "Sistema · pide confirmación", ["shut down", "power off"], "power", .red) {
                SystemActions.appleScript("tell application \"loginwindow\" to «event aevtrsdn»") },
            cmd("logout", "Cerrar sesión…", "Sistema · pide confirmación", ["log out", "logout"], "rectangle.portrait.and.arrow.right", .orange) {
                SystemActions.appleScript("tell application \"loginwindow\" to «event aevtlogo»") },
            cmd("trash", "Vaciar papelera", "Finder", ["empty trash"], "trash.fill", .graphite) {
                SystemActions.appleScript("tell application \"Finder\" to empty trash") },
            cmd("dark", "Alternar modo oscuro", "Apariencia", ["dark mode", "tema", "theme"], "circle.lefthalf.filled", .blue) {
                SystemActions.appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode") },
            cmd("shot", "Captura de pantalla", "Selecciona un área · se copia al portapapeles", ["screenshot", "screen capture"], "camera.viewfinder", .teal) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { SystemActions.shell("/usr/sbin/screencapture", ["-ic"]) } },
            cmd("reindex", "Reindexar apps", "MiyuCast", ["reload", "refresh"], "arrow.triangle.2.circlepath", .green, reindex),
            cmd("quit", "Salir de MiyuCast", "MiyuCast", ["quit miyucast"], "xmark", .red) { NSApp.terminate(nil) },
        ]
    }

    private static let panes: [(id: String, title: String, aliases: [String], symbol: String, color: OrbColor)] = [
        ("com.apple.wifi-settings-extension", "Wi‑Fi", ["wifi", "internet"], "wifi", .blue),
        ("com.apple.BluetoothSettings", "Bluetooth", [], "dot.radiowaves.left.and.right", .blue),
        ("com.apple.Network-Settings.extension", "Red", ["network"], "network", .blue),
        ("com.apple.Sound-Settings.extension", "Sonido", ["sound", "audio", "volumen"], "speaker.wave.2.fill", .pink),
        ("com.apple.Displays-Settings.extension", "Pantallas", ["displays", "monitor", "resolución"], "sun.max.fill", .blue),
        ("com.apple.Battery-Settings.extension*BatteryPreferences", "Batería", ["battery", "energía"], "battery.75percent", .green),
        ("com.apple.Keyboard-Settings.extension", "Teclado", ["keyboard"], "keyboard", .graphite),
        ("com.apple.Trackpad-Settings.extension", "Trackpad", [], "hand.point.up.left.fill", .graphite),
        ("com.apple.settings.PrivacySecurity.extension", "Privacidad y seguridad", ["privacy", "security", "permisos"], "hand.raised.fill", .blue),
        ("com.apple.systempreferences.GeneralSettings", "General", ["general"], "gearshape.fill", .graphite),
        ("com.apple.Notifications-Settings.extension", "Notificaciones", ["notifications"], "bell.badge.fill", .red),
        ("com.apple.Wallpaper-Settings.extension", "Fondo de pantalla", ["wallpaper"], "photo.fill", .teal),
        ("com.apple.Appearance-Settings.extension", "Apariencia", ["appearance"], "paintpalette.fill", .purple),
        ("com.apple.Users-Groups-Settings.extension", "Usuarios y grupos", ["users"], "person.2.fill", .graphite),
        ("com.apple.Software-Update-Settings.extension", "Actualización de software", ["software update"], "arrow.down.circle.fill", .blue),
        ("com.apple.Storage-Settings.extension", "Almacenamiento", ["storage", "disco"], "internaldrive.fill", .graphite),
    ]

    private static func settingsPanes() -> [Item] {
        panes.compactMap { p in
            guard let url = URL(string: "x-apple.systempreferences:\(p.id)") else { return nil }
            return Item(id: "set:" + p.id, title: p.title, subtitle: "Ajustes del Sistema", kind: .setting,
                        aliases: p.aliases, icon: .orb(symbol: p.symbol, color: p.color), action: .open(url))
        }
    }
}

/// Low-level helpers the commands run.
enum SystemActions {
    static func shell(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.qualityOfService = WorkQueues.processQoS   // the user just asked for it
        try? p.run()
    }

    static func appleScript(_ src: String) {
        // Serial: NSAppleScript is not meant to run on several threads at once.
        WorkQueues.systemActions.async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
        }
    }

    static func lockScreen() {
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
        } else {
            shell("/usr/bin/pmset", ["displaysleepnow"])
        }
    }
}
