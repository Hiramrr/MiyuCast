import Foundation

/// Sections shown in the high-density Settings master list (modeled after Mac OS X Sharing).
enum SettingsSection: String, CaseIterable {
    case general
    case appearance
    case agents
    case clipboard
    case files
    case calculator
    case web
    case commands
    case settingsPanes
    case memory
    case apps

    var title: String {
        switch self {
        case .general: return "General y atajos"
        case .appearance: return "Apariencia y temas"
        case .agents: return "Agentes (T3 Code)"
        case .clipboard: return "Portapapeles"
        case .files: return "Búsqueda de archivos"
        case .calculator: return "Calculadora y unidades"
        case .web: return "Atajos web y enlaces"
        case .commands: return "Comandos del sistema"
        case .settingsPanes: return "Ajustes del Sistema"
        case .memory: return "Memoria y aprendizaje"
        case .apps: return "Carpetas de apps"
        }
    }

    /// SF Symbol shown for core (non-toggleable) sections in the left column.
    var symbol: String {
        switch self {
        case .general: return "command"
        case .appearance: return "paintpalette.fill"
        case .agents: return "person.2.badge.gearshape.fill"
        case .clipboard: return "doc.on.clipboard"
        case .files: return "doc.text.magnifyingglass"
        case .calculator: return "plus.forwardslash.minus"
        case .web: return "globe"
        case .commands: return "bolt.fill"
        case .settingsPanes: return "gearshape.fill"
        case .memory: return "brain"
        case .apps: return "folder.fill"
        }
    }

    var description: String {
        switch self {
        case .general:
            return "Configura los atajos globales, el inicio automático con macOS y el comportamiento general del lanzador."
        case .appearance:
            return "Elige entre los 27 temas de MiyuCast, color de acento, densidad de filas y resultados visibles."
        case .agents:
            return "Muestra en Recientes el estado de tus hilos de T3 Code (si esperan aprobación o respuesta, siguen trabajando o ya terminaron)."
        case .clipboard:
            return "Guarda texto, enlaces, colores hex e imágenes copiadas para recuperarlos al instante desde MiyuCast."
        case .files:
            return "Busca archivos y carpetas mediante el índice de Spotlight tras una breve pausa y navega rutas con ~/ o /."
        case .calculator:
            return "Evalúa expresiones matemáticas (12*(3+4), sqrt(2), 5!) y convierte unidades (100 km a mi, 72 f a c)."
        case .web:
            return "Detecta direcciones web directas, atajos con prefijo (gh, yt, w, maps…) y búsqueda web de respaldo."
        case .commands:
            return "Ejecuta acciones de macOS desde el lanzador: bloquear, suspender, modo oscuro, silenciar y capturas."
        case .settingsPanes:
            return "Incluye los paneles de Ajustes del Sistema (Wi‑Fi, Bluetooth, Sonido, Batería…) en los resultados."
        case .memory:
            return "Aprende de lo que abres (frecencia y prefijos) y muestra «Lo que más usas» al abrir sin escribir."
        case .apps:
            return "Administra las carpetas donde MiyuCast busca aplicaciones instaladas y nombres localizados."
        }
    }

    /// Whether the left table displays an on/off checkbox for this section.
    var isToggleable: Bool {
        switch self {
        case .general, .appearance, .apps:
            return false
        case .agents, .clipboard, .files, .calculator, .web, .commands, .settingsPanes, .memory:
            return true
        }
    }

    var isEnabled: Bool {
        get {
            switch self {
            case .general, .appearance, .apps: return true
            case .agents: return Preferences.t3CodeAgentsEnabled
            case .clipboard: return Preferences.clipboardEnabled
            case .files: return Preferences.fileSearchEnabled
            case .calculator: return Preferences.calculatorEnabled || Preferences.unitConverterEnabled
            case .web: return Preferences.webFeaturesEnabled
            case .commands: return Preferences.systemCommandsEnabled
            case .settingsPanes: return Preferences.settingsPanesEnabled
            case .memory: return Preferences.learningEnabled
            }
        }
        set {
            switch self {
            case .general, .appearance, .apps: break
            case .agents: Preferences.t3CodeAgentsEnabled = newValue
            case .clipboard: Preferences.clipboardEnabled = newValue
            case .files: Preferences.fileSearchEnabled = newValue
            case .calculator:
                Preferences.calculatorEnabled = newValue
                Preferences.unitConverterEnabled = newValue
            case .web: Preferences.webFeaturesEnabled = newValue
            case .commands: Preferences.systemCommandsEnabled = newValue
            case .settingsPanes: Preferences.settingsPanesEnabled = newValue
            case .memory: Preferences.learningEnabled = newValue
            }
        }
    }

    var searchKeywords: String {
        switch self {
        case .general:
            return "general atajo hotkey espacio inicio sesion login vista previa preview punto abiertas memoria"
        case .appearance:
            return "apariencia tema theme aqua platinum archivo papel estudio cianotipo medianoche terminal moderno nord catppuccin dracula gruvbox acento color densidad compacta comoda filas"
        case .agents:
            return "agentes agents t3code t3 hilos threads ia ai estado trabajando esperando termino recientes"
        case .clipboard:
            return "portapapeles clipboard historial copiar imagenes png limite texto fijar vaciar"
        case .files:
            return "archivos carpetas spotlight buscar rutas path browser excluidas ignorar"
        case .calculator:
            return "calculadora unidades matematicas convertir km mi celsius fahrenheit gb mb"
        case .web:
            return "web enlaces url google duckduckgo kagi buscador prefijos bangs github youtube wikipedia diccionario definicion"
        case .commands:
            return "comandos sistema bloquear suspender apagar reiniciar cerrar sesion papelera modo oscuro silencio captura"
        case .settingsPanes:
            return "ajustes sistema macos wifi bluetooth sonido pantalla bateria teclado privacidad"
        case .memory:
            return "memoria aprendizaje frecencia historial recordar mas usado recents olvidar"
        case .apps:
            return "apps aplicaciones carpetas escanear reindexar catalogo"
        }
    }

    func matches(filter: String) -> Bool {
        let q = filter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        let hay = (title + " " + description + " " + searchKeywords)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let needle = q.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        return needle.split(separator: " ").allSatisfy { hay.contains($0) }
    }
}
