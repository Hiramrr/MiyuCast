import Foundation
import MiyuCore

/// System Settings panes, opened through their x-apple.systempreferences URL.
enum SettingsPanes {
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

    static var all: [Item] {
        panes.compactMap { p in
            guard let url = URL(string: "x-apple.systempreferences:\(p.id)") else { return nil }
            return Item(id: "set:" + p.id, title: p.title, subtitle: "Ajustes del Sistema", kind: .setting,
                        aliases: p.aliases, icon: .orb(symbol: p.symbol, color: p.color), action: .open(url))
        }
    }
}
