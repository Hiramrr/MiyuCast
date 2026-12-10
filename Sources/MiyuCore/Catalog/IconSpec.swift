import Foundation

/// Colors of the built-in command icons (each theme draws them its own way).
public enum OrbColor {
    case blue, red, yellow, green, purple, orange, graphite, teal, pink

    public var colors: (dark: UInt32, light: UInt32) {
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

/// How a result's icon is obtained.
public enum IconSpec {
    case file(String)
    case thumbnail(String)   // Quick Look preview of the file's content (images, PDFs, videos…)
    case imageFile(String)   // Local image file rendered directly via ImageIO thumbnailing
    case orb(symbol: String, color: OrbColor)
    case agentProvider(provider: String, status: AgentStatus)
    case logo(String)        // A service's official logo (Resources/ServiceLogos/<name>.png)

    public var cacheKey: String {
        switch self {
        case .file(let p): return p
        case .thumbnail(let p): return "thumb:" + p
        case .imageFile(let p): return "img:" + p
        case .orb(let s, let c): return "orb:\(s):\(c)"
        case .agentProvider(let p, let st): return "provider:\(p.lowercased()):\(st.rawValue)"
        case .logo(let name): return "logo:" + name
        }
    }
}
