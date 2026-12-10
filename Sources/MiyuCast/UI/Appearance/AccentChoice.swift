import AppKit

/// The accent color setting (selection, caret, matched letters; the phosphor in Terminal).
enum AccentChoice: String, CaseIterable {
    case system, blue, purple, pink, red, orange, yellow, green, graphite

    var name: String {
        switch self {
        case .system: return "Del sistema"
        case .blue: return "Azul"
        case .purple: return "Morado"
        case .pink: return "Rosa"
        case .red: return "Rojo"
        case .orange: return "Naranja"
        case .yellow: return "Amarillo"
        case .green: return "Verde"
        case .graphite: return "Grafito"
        }
    }

    /// nil means "the theme's own default" (the system accent for modern themes).
    var color: NSColor? {
        switch self {
        case .system: return nil
        case .blue: return NSColor(hex: 0x006CE8)
        case .purple: return NSColor(hex: 0x9340D6)
        case .pink: return NSColor(hex: 0xD62A67)
        case .red: return NSColor(hex: 0xD63229)
        case .orange: return NSColor(hex: 0xF7900A)
        case .yellow: return NSColor(hex: 0xF5C400)
        case .green: return NSColor(hex: 0x30B850)
        case .graphite: return NSColor(hex: 0x8C8C92)
        }
    }
}
