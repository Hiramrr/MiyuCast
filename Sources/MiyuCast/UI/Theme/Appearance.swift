import AppKit

enum ThemeID: String, CaseIterable {
    case aqua, aquaGraphite, platinum, system, modernLight, modernDark, nord, terminal, archivo, archivoLight, archivoDark

    var name: String {
        switch self {
        case .aqua: return "Aqua"
        case .aquaGraphite: return "Aqua Grafito"
        case .platinum: return "Platinum (Mac OS 9)"
        case .system: return "Moderno (claro u oscuro según el sistema)"
        case .modernLight: return "Moderno claro"
        case .modernDark: return "Moderno oscuro"
        case .nord: return "Nord"
        case .terminal: return "Terminal"
        case .archivo: return "Archivo (claro u oscuro según el sistema)"
        case .archivoLight: return "Archivo claro"
        case .archivoDark: return "Archivo oscuro"
        }
    }

    /// Light or dark depends on the system's appearance.
    var followsSystem: Bool { self == .system || self == .archivo }

    /// Whether the accent color setting changes this theme.
    var usesAccent: Bool {
        switch self {
        case .system, .modernLight, .modernDark, .nord, .terminal: return true
        case .aqua, .aquaGraphite, .platinum, .archivo, .archivoLight, .archivoDark: return false
        }
    }
}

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
        case .blue: return NSColor(hex: 0x0A7AFF)
        case .purple: return NSColor(hex: 0xA550E0)
        case .pink: return NSColor(hex: 0xF0407A)
        case .red: return NSColor(hex: 0xF0453A)
        case .orange: return NSColor(hex: 0xF7900A)
        case .yellow: return NSColor(hex: 0xF5C400)
        case .green: return NSColor(hex: 0x30B850)
        case .graphite: return NSColor(hex: 0x8C8C92)
        }
    }
}

enum Density: String, CaseIterable {
    case comfortable, compact

    var name: String { self == .comfortable ? "Cómoda" : "Compacta" }
    var rowHeight: CGFloat { self == .comfortable ? 46 : 34 }
}

/// The user's look-and-feel settings, and the theme they resolve to. Changing anything posts
/// `didChange`; the launcher window is then rebuilt with the new theme.
enum Appearance {
    static let didChange = Notification.Name("MiyuCastAppearanceDidChange")
    static let visibleRowOptions = [5, 8, 10, 12]

    struct Settings: Equatable {
        var theme: ThemeID
        var accent: AccentChoice
        var density: Density
        var visibleRows: Int
    }

    /// MIYU_THEME / MIYU_ACCENT / MIYU_DENSITY / MIYU_ROWS override the saved settings
    /// (used by `--snapshot` to render every theme).
    private static let env = ProcessInfo.processInfo.environment

    private static var cachedSettings: Settings?
    private static var cachedTheme: ThemeRenderer?
    /// Look shown while the user browses "Tema: …" results in the launcher; never saved.
    private static var previewSettings: Settings?
    private static var cachedPreviewTheme: ThemeRenderer?

    /// Snapshots cannot capture window blur, so they draw solid backgrounds.
    static var allowsBlur = true

    /// The settings in effect (the previewed ones while browsing themes).
    static var settings: Settings { previewSettings ?? savedSettings }

    /// What the user chose, ignoring any preview.
    static var savedSettings: Settings {
        if let s = cachedSettings { return s }
        let s = Settings(
            theme: env["MIYU_THEME"].flatMap(ThemeID.init) ?? Preferences.theme,
            accent: env["MIYU_ACCENT"].flatMap(AccentChoice.init) ?? Preferences.accent,
            density: env["MIYU_DENSITY"].flatMap(Density.init) ?? Preferences.density,
            visibleRows: env["MIYU_ROWS"].flatMap(Int.init) ?? Preferences.visibleRows)
        cachedSettings = s
        return s
    }

    static var theme: ThemeRenderer {
        if let p = previewSettings {
            if let t = cachedPreviewTheme { return t }
            let t = makeTheme(p)
            cachedPreviewTheme = t
            return t
        }
        if let t = cachedTheme { return t }
        let t = makeTheme(settings)
        cachedTheme = t
        return t
    }

    private static func makeTheme(_ s: Settings) -> ThemeRenderer {
        let dark = systemIsDark
        let t = Themes.make(s.theme, accent: s.accent, systemIsDark: dark)
        t.cacheKey = "\(s.theme.rawValue)/\(s.accent.rawValue)/\(dark)"
        return t
    }

    /// Shows `settings` without saving them (nil goes back to the saved look). Returns
    /// whether the look in effect changed.
    @discardableResult
    static func preview(_ settings: Settings?) -> Bool {
        let p = settings == savedSettings ? nil : settings
        guard p != previewSettings else { return false }
        previewSettings = p
        cachedPreviewTheme = nil
        return true
    }

    static var systemIsDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    /// Saves a change and rebuilds the launcher. `reopen` shows it again right away (used when
    /// the change was picked from the launcher itself, so the new look is visible at once).
    static func update(reopen: Bool = false, _ change: (inout Settings) -> Void) {
        var s = savedSettings
        change(&s)
        Preferences.theme = s.theme
        Preferences.accent = s.accent
        Preferences.density = s.density
        Preferences.visibleRows = s.visibleRows
        invalidate(reopen: reopen)
    }

    private static func invalidate(reopen: Bool = false) {
        cachedSettings = nil
        cachedTheme = nil
        previewSettings = nil
        cachedPreviewTheme = nil
        NotificationCenter.default.post(name: didChange, object: nil, userInfo: ["reopen": reopen])
    }

    /// Follows the system's light/dark switch and accent color.
    static func observeSystem() {
        let dnc = DistributedNotificationCenter.default()
        for name in ["AppleInterfaceThemeChangedNotification", "AppleColorPreferencesChangedNotification"] {
            dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { _ in
                let s = savedSettings
                if s.theme.followsSystem || (s.accent == .system && s.theme.usesAccent) { invalidate() }
            }
        }
    }
}
