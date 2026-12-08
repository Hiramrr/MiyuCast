import AppKit

enum ItemKind {
    case app, command, setting, file, folder, calc, web, url

    var label: String {
        switch self {
        case .app: return "App"
        case .command: return "Comando"
        case .setting: return "Ajuste"
        case .file: return "Archivo"
        case .folder: return "Carpeta"
        case .calc: return "Cálculo"
        case .web: return "Web"
        case .url: return "Enlace"
        }
    }

    /// Small prior so apps win ties against commands and files.
    var weight: Float {
        switch self {
        case .app: return 0.3
        case .command: return 0.05
        case .setting: return 0
        case .file: return -0.3
        case .folder: return -0.2
        default: return 0
        }
    }

    var remembers: Bool {
        switch self {
        case .calc, .web, .url: return false
        default: return true
        }
    }
}

enum OrbColor {
    case blue, red, yellow, green, purple, orange, graphite, teal, pink

    var colors: (dark: UInt32, light: UInt32) {
        switch self {
        case .blue: return (0x1C56C8, 0x8CCBFF)
        case .red: return (0xA81E17, 0xFF8F80)
        case .yellow: return (0xB06F00, 0xFFE680)
        case .green: return (0x26801A, 0xA6F07F)
        case .purple: return (0x5B27A8, 0xCDA4FF)
        case .orange: return (0xB84C06, 0xFFBE7A)
        case .graphite: return (0x4D5762, 0xCFD6DE)
        case .teal: return (0x0B7482, 0x86EAF5)
        case .pink: return (0xAA1F66, 0xFFA6D2)
        }
    }
}

enum IconSpec {
    case file(String)
    case thumbnail(String)   // Quick Look preview of the file's content (images, PDFs, videos…)
    case orb(symbol: String, color: OrbColor)

    var cacheKey: String {
        switch self {
        case .file(let p): return p
        case .thumbnail(let p): return "thumb:" + p
        case .orb(let s, let c): return "orb:\(s):\(c)"
        }
    }
}

enum Action {
    case openApp(URL)
    case open(URL)
    case run(() -> Void)
    case copy(String)
}

final class Item {
    let id: String
    let title: String
    let subtitle: String
    let kind: ItemKind
    let keys: [SearchKey]      // keys[0] is the title; the rest are aliases
    let icon: IconSpec
    let action: Action
    let path: String?

    init(id: String, title: String, subtitle: String, kind: ItemKind, aliases: [String] = [],
         icon: IconSpec, action: Action, path: String? = nil) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        var keys = [SearchKey(title)]
        var seen: Set<String> = [title.lowercased()]
        for a in aliases where seen.insert(a.lowercased()).inserted { keys.append(SearchKey(a)) }
        self.keys = keys
        self.icon = icon
        self.action = action
        self.path = path
    }
}

// MARK: - Applications

enum AppScanner {
    static var roots: [String] {
        ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications",
         "/System/Library/CoreServices/Applications"]
    }
    static let extras = ["/System/Library/CoreServices/Finder.app"]

    /// Language codes the user reads besides the primary one ("es" for es-MX, etc.).
    static let extraLanguages: [String] = {
        var codes: [String] = []
        for l in Locale.preferredLanguages {
            let code = String(l.prefix { $0 != "-" && $0 != "_" })
            if !codes.contains(code) { codes.append(code) }
        }
        if !codes.contains("es") { codes.append("es") }
        return Array(codes.prefix(4))
    }()

    /// App names in other languages, read from InfoPlist.loctable (system apps) or
    /// <lang>.lproj/InfoPlist.strings (third-party apps). Lets "calculadora" find Calculator.
    static func localizedNames(_ appPath: String) -> [String] {
        let res = appPath + "/Contents/Resources"
        let fm = FileManager.default
        var names: [String] = []
        func pick(_ d: [String: Any]?) {
            guard let d else { return }
            if let n = (d["CFBundleDisplayName"] ?? d["CFBundleName"]) as? String, !n.isEmpty, !names.contains(n) { names.append(n) }
        }
        if let data = fm.contents(atPath: res + "/InfoPlist.loctable"),
           let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            for lang in extraLanguages {
                let key = table.keys.first { $0 == lang } ?? table.keys.sorted().first { $0.hasPrefix(lang + "_") || $0.hasPrefix(lang + "-") }
                if let key { pick(table[key] as? [String: Any]) }
            }
        } else if let dirs = try? fm.contentsOfDirectory(atPath: res) {
            for lang in extraLanguages {
                if let dir = dirs.first(where: { $0 == lang + ".lproj" }) ?? dirs.sorted().first(where: { $0.hasPrefix(lang + "_") && $0.hasSuffix(".lproj") }) {
                    pick(NSDictionary(contentsOfFile: res + "/" + dir + "/InfoPlist.strings") as? [String: Any])
                }
            }
        }
        return names
    }

    /// Cheap change detector: modification dates of the app folders.
    static func signature() -> String {
        (roots + roots.map { $0 + "/Utilities" }).map { p -> String in
            let d = (try? FileManager.default.attributesOfItem(atPath: p)[.modificationDate] as? Date) ?? nil
            return String(d?.timeIntervalSince1970 ?? 0)
        }.joined(separator: "|")
    }

    static func scan() -> [Item] {
        let fm = FileManager.default
        var seen = Set<String>()
        var found: [(path: String, name: String, base: String)] = []

        func add(_ path: String) {
            guard seen.insert(path).inserted else { return }
            let base = String((path as NSString).lastPathComponent.dropLast(4))
            var name = fm.displayName(atPath: path)
            if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
            found.append((path, name, base))
        }

        func walk(_ dir: String, depth: Int) {
            guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { return }
            for e in entries.sorted() where !e.hasPrefix(".") {
                let full = dir + "/" + e
                if e.hasSuffix(".app") { add(full) }
                else if depth > 0 {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue { walk(full, depth: depth - 1) }
                }
            }
        }
        for r in roots { walk(r, depth: 2) }
        for e in extras where fm.fileExists(atPath: e) { add(e) }

        // Two apps with the same visible name (e.g. "Siri" and "Siri AI"): show file names instead.
        var nameCount: [String: Int] = [:]
        for f in found { nameCount[f.name.lowercased(), default: 0] += 1 }
        var titles = Set<String>()
        var out: [Item] = []
        out.reserveCapacity(found.count)
        for f in found {
            let title = nameCount[f.name.lowercased()]! > 1 ? f.base : f.name
            guard titles.insert(title.lowercased()).inserted else { continue }
            let parent = (f.path as NSString).deletingLastPathComponent
            out.append(Item(id: f.path, title: title, subtitle: (parent as NSString).abbreviatingWithTildeInPath,
                            kind: .app, aliases: [f.base, f.name] + autoreleasepool { localizedNames(f.path) }, icon: .file(f.path),
                            action: .openApp(URL(fileURLWithPath: f.path)), path: f.path))
        }
        return out
    }
}

// MARK: - System commands & settings

enum SystemCommands {
    static func shell(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }

    static func appleScript(_ src: String) {
        DispatchQueue.global(qos: .userInitiated).async {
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

    static func build(reindex: @escaping () -> Void) -> [Item] {
        func cmd(_ id: String, _ title: String, _ sub: String, _ aliases: [String], _ sym: String, _ color: OrbColor,
                 _ f: @escaping () -> Void) -> Item {
            Item(id: "cmd:" + id, title: title, subtitle: sub, kind: .command, aliases: aliases,
                 icon: .orb(symbol: sym, color: color), action: .run(f))
        }
        var items: [Item] = [
            cmd("lock", "Bloquear pantalla", "Sistema", ["lock screen"], "lock.fill", .graphite, lockScreen),
            cmd("sleep", "Suspender", "Sistema", ["sleep", "dormir"], "moon.fill", .purple) {
                shell("/usr/bin/pmset", ["sleepnow"]) },
            cmd("displaysleep", "Apagar pantalla", "Sistema", ["display sleep", "screen off"], "display", .graphite) {
                shell("/usr/bin/pmset", ["displaysleepnow"]) },
            cmd("restart", "Reiniciar…", "Sistema · pide confirmación", ["restart", "reboot"], "arrow.clockwise", .orange) {
                appleScript("tell application \"loginwindow\" to «event aevtrrst»") },
            cmd("shutdown", "Apagar…", "Sistema · pide confirmación", ["shut down", "power off"], "power", .red) {
                appleScript("tell application \"loginwindow\" to «event aevtrsdn»") },
            cmd("logout", "Cerrar sesión…", "Sistema · pide confirmación", ["log out", "logout"], "rectangle.portrait.and.arrow.right", .orange) {
                appleScript("tell application \"loginwindow\" to «event aevtlogo»") },
            cmd("trash", "Vaciar papelera", "Finder", ["empty trash"], "trash.fill", .graphite) {
                appleScript("tell application \"Finder\" to empty trash") },
            cmd("dark", "Alternar modo oscuro", "Apariencia", ["dark mode", "tema", "theme"], "circle.lefthalf.filled", .blue) {
                appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode") },
            cmd("shot", "Captura de pantalla", "Selecciona un área · se copia al portapapeles", ["screenshot", "screen capture"], "camera.viewfinder", .teal) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { shell("/usr/sbin/screencapture", ["-ic"]) } },
            cmd("reindex", "Reindexar apps", "MiyuCast", ["reload", "refresh"], "arrow.triangle.2.circlepath", .green, reindex),
            cmd("quit", "Salir de MiyuCast", "MiyuCast", ["quit miyucast"], "xmark", .red) { NSApp.terminate(nil) },
        ]

        let panes: [(String, String, [String], String, OrbColor)] = [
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
        for (pane, title, aliases, sym, color) in panes {
            guard let url = URL(string: "x-apple.systempreferences:\(pane)") else { continue }
            items.append(Item(id: "set:" + pane, title: title, subtitle: "Ajustes del Sistema", kind: .setting,
                              aliases: aliases, icon: .orb(symbol: sym, color: color), action: .open(url)))
        }
        return items
    }
}
