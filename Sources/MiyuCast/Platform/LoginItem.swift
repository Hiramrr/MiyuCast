import AppKit
import Foundation
import ServiceManagement

/// "Open at login", through SMAppService.
enum LoginItem {
    /// On, or registered and waiting for your OK in System Settings → General → Login Items
    /// (macOS starts it once you allow it), so the switch shows what you chose.
    static var isEnabled: Bool {
        let s = SMAppService.mainApp.status
        return s == .enabled || s == .requiresApproval
    }

    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func setEnabled(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static func toggle() throws { try setEnabled(!isEnabled) }

    /// One line for Settings about what macOS will do at the next start.
    static var statusText: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Activo: se abre sola al encender la computadora."
        case .requiresApproval:
            return "macOS pide tu permiso en Ítems de inicio."
        case .notFound:
            return Bundle.main.bundlePath.hasPrefix("/Applications/")
                ? "Desactivado: tendrás que abrirla a mano."
                : "Solo funciona con MiyuCast.app dentro de /Applications."
        default:
            return "Desactivado: tendrás que abrirla a mano."
        }
    }

    /// System Settings → General → Login Items.
    static func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }

    /// First run from /Applications: start at login automatically (it replaces Raycast/Spotlight).
    static func enableOnFirstRun() {
        guard !Preferences.loginConfigured, Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        Preferences.loginConfigured = true
        try? SMAppService.mainApp.register()
    }
}
