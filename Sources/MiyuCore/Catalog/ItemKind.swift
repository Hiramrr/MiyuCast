import Foundation

public enum ItemKind {
    case app, command, setting, file, folder, calc, web, url, clipboardText, clipboardImage, agent

    public var label: String {
        switch self {
        case .app: return "App"
        case .command: return "Comando"
        case .setting: return "Ajuste"
        case .file: return "Archivo"
        case .folder: return "Carpeta"
        case .calc: return "Cálculo"
        case .web: return "Web"
        case .url: return "Enlace"
        case .clipboardText: return "Texto"
        case .clipboardImage: return "Imagen"
        case .agent: return "Agente"
        }
    }

    /// Small prior so apps win ties against commands and files.
    public var weight: Float {
        switch self {
        case .app: return 0.3
        case .command: return 0.05
        case .setting: return 0
        case .file: return -0.3
        case .folder: return -0.2
        default: return 0
        }
    }

    /// Whether opening it teaches frecency (a calculation, clipboard entry or live agent is not remembered).
    public var remembers: Bool {
        self != .calc && self != .clipboardText && self != .clipboardImage && self != .agent
    }
}
