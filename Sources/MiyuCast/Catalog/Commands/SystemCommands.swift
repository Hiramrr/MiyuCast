import AppKit
import MiyuCore

/// Everything built in that the launcher can run: system commands (lock, sleep, dark mode…),
/// MiyuCast's own appearance commands and System Settings panes.
enum SystemCommands {
    static let clipboardCommandID = "cmd:clipboard"
    static let agentsCommandID = "cmd:agents"
    static let appsCommandID = "cmd:apps"
    static let settingsCommandID = "cmd:settings"

    struct CommandSummary {
        let id: String
        let title: String
        let subtitle: String
        let isDestructive: Bool
    }

    static let systemSummaries: [CommandSummary] = [
        CommandSummary(id: "lock", title: "Bloquear pantalla", subtitle: "Sistema · lock screen", isDestructive: false),
        CommandSummary(id: "sleep", title: "Suspender", subtitle: "Sistema · sleep, dormir", isDestructive: false),
        CommandSummary(id: "displaysleep", title: "Apagar pantalla", subtitle: "Sistema · display sleep", isDestructive: false),
        CommandSummary(id: "dark", title: "Alternar modo oscuro", subtitle: "Apariencia · dark mode", isDestructive: false),
        CommandSummary(id: "mute", title: "Silenciar sonido", subtitle: "Audio · mute, volumen", isDestructive: false),
        CommandSummary(id: "shot", title: "Captura de pantalla", subtitle: "Área al portapapeles", isDestructive: false),
        CommandSummary(id: "restart", title: "Reiniciar…", subtitle: "Sistema · pide confirmación", isDestructive: true),
        CommandSummary(id: "shutdown", title: "Apagar…", subtitle: "Sistema · pide confirmación", isDestructive: true),
        CommandSummary(id: "logout", title: "Cerrar sesión…", subtitle: "Sistema · pide confirmación", isDestructive: true),
        CommandSummary(id: "trash", title: "Vaciar papelera", subtitle: "Finder · empty trash", isDestructive: true),
    ]

    static func build(reindex: @escaping () -> Void, openSettings: @escaping () -> Void = {}) -> [Item] {
        var list = appCommands(reindex: reindex, openSettings: openSettings)
        if Preferences.systemCommandsEnabled {
            list += systemCommands(includeDestructive: Preferences.destructiveCommandsEnabled)
        }
        list += AppearanceCommands.all
        if Preferences.settingsPanesEnabled {
            list += SettingsPanes.all
        }
        return list
    }

    private static func cmd(_ id: String, _ title: String, _ sub: String, _ aliases: [String], _ sym: String, _ color: OrbColor,
                            _ f: @escaping () -> Void) -> Item {
        Item(id: "cmd:" + id, title: title, subtitle: sub, kind: .command, aliases: aliases,
             icon: .orb(symbol: sym, color: color), action: .run(f))
    }

    private static func appCommands(reindex: @escaping () -> Void, openSettings: @escaping () -> Void) -> [Item] {
        var out: [Item] = [
            cmd("settings", "Configuración de MiyuCast", "MiyuCast · preferencias, temas y módulos",
                ["configuracion", "preferencias", "settings", "preferences", "ajustes miyucast", "config", "opciones"],
                "slider.horizontal.3", .blue, openSettings),
            cmd("apps", "Todas las apps", "MiyuCast · cuadrícula de apps instaladas, como Launchpad",
                ["apps", "aplicaciones", "launchpad", "programas", "biblioteca de apps", "app library", "todas"],
                "square.grid.3x3.fill", .purple) {},
            cmd("reindex", "Reindexar apps", "MiyuCast", ["reload", "refresh"], "arrow.triangle.2.circlepath", .green, reindex),
            cmd("quit", "Salir de MiyuCast", "MiyuCast", ["quit miyucast"], "xmark", .red) { NSApp.terminate(nil) },
        ]
        if Preferences.t3CodeAgentsEnabled {
            out.insert(
                cmd("agents", "Agentes de T3 Code", "T3 Code · estado de hilos activos y recientes",
                    ["agentes", "agents", "t3code", "t3", "hilos", "threads", "ia", "ai"],
                    "person.2.badge.gearshape.fill", .orange) {},
                at: 0
            )
        }
        if Preferences.clipboardEnabled {
            out.insert(
                cmd("clipboard", "Historial del portapapeles", "MiyuCast · texto e imágenes copiados",
                    ["clipboard", "portapapeles", "clip", "historial", "copiado", "imagenes", "fotos"],
                    "doc.on.clipboard.fill", .blue) {},
                at: 0
            )
        }
        return out
    }

    private static func systemCommands(includeDestructive: Bool) -> [Item] {
        var list: [Item] = [
            cmd("lock", "Bloquear pantalla", "Sistema", ["lock screen"], "lock.fill", .graphite, SystemActions.lockScreen),
            cmd("sleep", "Suspender", "Sistema", ["sleep", "dormir"], "moon.fill", .purple) {
                SystemActions.shell("/usr/bin/pmset", ["sleepnow"]) },
            cmd("displaysleep", "Apagar pantalla", "Sistema", ["display sleep", "screen off"], "display", .graphite) {
                SystemActions.shell("/usr/bin/pmset", ["displaysleepnow"]) },
            cmd("dark", "Alternar modo oscuro", "Apariencia", ["dark mode", "tema", "theme"], "circle.lefthalf.filled", .blue) {
                SystemActions.appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode") },
            cmd("mute", "Silenciar sonido", "Audio · alternar silencio", ["mute", "unmute", "silencio", "volumen", "audio"], "speaker.slash.fill", .pink) {
                SystemActions.appleScript("set volume output muted not (output muted of (get volume settings))") },
            cmd("shot", "Captura de pantalla", "Selecciona un área · se copia al portapapeles", ["screenshot", "screen capture"], "camera.viewfinder", .teal) {
                SystemActions.shell("/usr/sbin/screencapture", ["-ic"], delay: 0.2) },
        ]
        if includeDestructive {
            list += [
                cmd("restart", "Reiniciar…", "Sistema · pide confirmación", ["restart", "reboot"], "arrow.clockwise", .orange) {
                    SystemActions.appleScript("tell application \"loginwindow\" to «event aevtrrst»") },
                cmd("shutdown", "Apagar…", "Sistema · pide confirmación", ["shut down", "power off"], "power", .red) {
                    SystemActions.appleScript("tell application \"loginwindow\" to «event aevtrsdn»") },
                cmd("logout", "Cerrar sesión…", "Sistema · pide confirmación", ["log out", "logout"], "rectangle.portrait.and.arrow.right", .orange) {
                    SystemActions.appleScript("tell application \"loginwindow\" to «event aevtlogo»") },
                cmd("trash", "Vaciar papelera", "Finder", ["empty trash"], "trash.fill", .graphite) {
                    SystemActions.appleScript("tell application \"Finder\" to empty trash") },
            ]
        }
        return list
    }
}
