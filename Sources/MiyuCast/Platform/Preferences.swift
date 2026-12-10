import Foundation
import MiyuCore

/// Default fallback web search engine used at the bottom of launcher results.
enum WebSearchEngine: String, CaseIterable {
    case google
    case duckDuckGo
    case kagi
    case none

    var name: String {
        switch self {
        case .google: return "Google"
        case .duckDuckGo: return "DuckDuckGo"
        case .kagi: return "Kagi"
        case .none: return "Ninguno"
        }
    }

    /// Official logo in Resources/ServiceLogos, when there is one.
    var logo: String? {
        switch self {
        case .google: return "google"
        case .duckDuckGo: return "duckduckgo"
        case .kagi, .none: return nil
        }
    }

    func url(for query: String) -> URL? {
        switch self {
        case .google:
            var c = URLComponents(string: "https://www.google.com/search")
            c?.queryItems = [URLQueryItem(name: "q", value: query)]
            return c?.url
        case .duckDuckGo:
            var c = URLComponents(string: "https://duckduckgo.com/")
            c?.queryItems = [URLQueryItem(name: "q", value: query)]
            return c?.url
        case .kagi:
            var c = URLComponents(string: "https://kagi.com/search")
            c?.queryItems = [URLQueryItem(name: "q", value: query)]
            return c?.url
        case .none:
            return nil
        }
    }
}

/// User-defined web prefix shortcut (e.g. prefix "mdn", urlTemplate "https://developer.mozilla.org/search?q=%@").
struct CustomWebBang: Codable, Equatable {
    var prefix: String
    var name: String
    var urlTemplate: String

    func url(for query: String) -> URL? {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        if urlTemplate.contains("%@") {
            return URL(string: urlTemplate.replacingOccurrences(of: "%@", with: encoded))
        }
        return URL(string: urlTemplate + encoded)
    }
}

/// Every setting MiyuCast stores in UserDefaults (frecency keeps its own keys).
enum Preferences {
    static let didChange = Notification.Name("MiyuCastPreferencesDidChange")
    static let clipboardLimitOptions = [50, 100, 200, 500]

    private static var defaults: UserDefaults { .standard }

    private static func bool(_ key: String, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }

    private static func notify() {
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    // MARK: - Hotkeys & Startup

    static var hotKeyPreset: Int {
        get { min(max(0, defaults.integer(forKey: "hotkeyPreset")), HotKey.presets.count - 1) }
        set { defaults.set(newValue, forKey: "hotkeyPreset"); notify() }
    }

    static var clipboardHotKeyPreset: Int {
        get { min(max(0, defaults.integer(forKey: "clipboardHotKeyPreset")), HotKey.clipboardPresets.count - 1) }
        set { defaults.set(newValue, forKey: "clipboardHotKeyPreset"); notify() }
    }

    /// Set once the app has turned on "open at login" by itself.
    static var loginConfigured: Bool {
        get { defaults.bool(forKey: "loginConfigured") }
        set { defaults.set(newValue, forKey: "loginConfigured") }
    }

    /// Set after the launcher was shown once on first run.
    static var welcomed: Bool {
        get { defaults.bool(forKey: "welcomed") }
        set { defaults.set(newValue, forKey: "welcomed") }
    }

    // MARK: - Appearance

    static var theme: ThemeID {
        get { defaults.string(forKey: "theme").flatMap(ThemeID.init) ?? .aqua }
        set { defaults.set(newValue.rawValue, forKey: "theme") }
    }

    static var accent: AccentChoice {
        get { defaults.string(forKey: "accent").flatMap(AccentChoice.init) ?? .system }
        set { defaults.set(newValue.rawValue, forKey: "accent") }
    }

    static var density: Density {
        get { defaults.string(forKey: "density").flatMap(Density.init) ?? .comfortable }
        set { defaults.set(newValue.rawValue, forKey: "density") }
    }

    static var visibleRows: Int {
        get { let n = defaults.integer(forKey: "visibleRows"); return Appearance.visibleRowOptions.contains(n) ? n : 8 }
        set { defaults.set(newValue, forKey: "visibleRows") }
    }

    static var previewEnabled: Bool {
        get { bool("previewEnabled", default: true) }
        set { defaults.set(newValue, forKey: "previewEnabled"); notify() }
    }

    static var showRunningIndicator: Bool {
        get { bool("showRunningIndicator", default: true) }
        set { defaults.set(newValue, forKey: "showRunningIndicator"); notify() }
    }

    // MARK: - Clipboard

    static var clipboardEnabled: Bool {
        get { bool("clipboardEnabled", default: true) }
        set { defaults.set(newValue, forKey: "clipboardEnabled"); notify() }
    }

    static var clipboardSaveImages: Bool {
        get { bool("clipboardSaveImages", default: true) }
        set { defaults.set(newValue, forKey: "clipboardSaveImages"); notify() }
    }

    static var clipboardMaxEntries: Int {
        get {
            let n = defaults.integer(forKey: "clipboardMaxEntries")
            return clipboardLimitOptions.contains(n) ? n : 100
        }
        set { defaults.set(newValue, forKey: "clipboardMaxEntries"); notify() }
    }

    // MARK: - Files & Paths

    static var fileSearchEnabled: Bool {
        get { bool("fileSearchEnabled", default: true) }
        set { defaults.set(newValue, forKey: "fileSearchEnabled"); notify() }
    }

    static var fileSearchScopeAll: Bool {
        get { bool("fileSearchScopeAll", default: false) }
        set { defaults.set(newValue, forKey: "fileSearchScopeAll"); notify() }
    }

    static var pathBrowserEnabled: Bool {
        get { bool("pathBrowserEnabled", default: true) }
        set { defaults.set(newValue, forKey: "pathBrowserEnabled"); notify() }
    }

    static var excludedFolders: [String] {
        get { defaults.stringArray(forKey: "excludedFolders") ?? [] }
        set { defaults.set(newValue, forKey: "excludedFolders"); notify() }
    }

    // MARK: - Calculator & Units

    static var calculatorEnabled: Bool {
        get { bool("calculatorEnabled", default: true) }
        set { defaults.set(newValue, forKey: "calculatorEnabled"); notify() }
    }

    static var unitConverterEnabled: Bool {
        get { bool("unitConverterEnabled", default: true) }
        set { defaults.set(newValue, forKey: "unitConverterEnabled"); notify() }
    }

    // MARK: - Web & Links

    static var webFeaturesEnabled: Bool {
        get { bool("webFeaturesEnabled", default: true) }
        set { defaults.set(newValue, forKey: "webFeaturesEnabled"); notify() }
    }

    static var directLinksEnabled: Bool {
        get { bool("directLinksEnabled", default: true) }
        set { defaults.set(newValue, forKey: "directLinksEnabled"); notify() }
    }

    static var defaultSearchEngine: WebSearchEngine {
        get { defaults.string(forKey: "defaultSearchEngine").flatMap(WebSearchEngine.init) ?? .google }
        set { defaults.set(newValue.rawValue, forKey: "defaultSearchEngine"); notify() }
    }

    static var customWebBangs: [CustomWebBang] {
        get {
            guard let data = defaults.data(forKey: "customWebBangs"),
                  let list = try? JSONDecoder().decode([CustomWebBang].self, from: data) else { return [] }
            return list
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: "customWebBangs")
            }
            notify()
        }
    }

    // MARK: - System Commands & Settings Panes

    static var systemCommandsEnabled: Bool {
        get { bool("systemCommandsEnabled", default: true) }
        set { defaults.set(newValue, forKey: "systemCommandsEnabled"); notify() }
    }

    static var destructiveCommandsEnabled: Bool {
        get { bool("destructiveCommandsEnabled", default: true) }
        set { defaults.set(newValue, forKey: "destructiveCommandsEnabled"); notify() }
    }

    static var settingsPanesEnabled: Bool {
        get { bool("settingsPanesEnabled", default: true) }
        set { defaults.set(newValue, forKey: "settingsPanesEnabled"); notify() }
    }

    // MARK: - Learning & Memory

    static var learningEnabled: Bool {
        get { bool("learningEnabled", default: true) }
        set { defaults.set(newValue, forKey: "learningEnabled"); notify() }
    }

    static var showRecentsWhenEmpty: Bool {
        get { bool("showRecentsWhenEmpty", default: true) }
        set { defaults.set(newValue, forKey: "showRecentsWhenEmpty"); notify() }
    }

    // MARK: - Agents (T3 Code)

    static let t3CodeAgentRecentsOptions = [2, 3, 4]

    static var t3CodeAgentsEnabled: Bool {
        get { bool("t3CodeAgentsEnabled", default: true) }
        set { defaults.set(newValue, forKey: "t3CodeAgentsEnabled"); notify() }
    }

    static var t3CodeAgentsMaxInRecents: Int {
        get {
            let n = defaults.integer(forKey: "t3CodeAgentsMaxInRecents")
            return t3CodeAgentRecentsOptions.contains(n) ? n : 3
        }
        set { defaults.set(newValue, forKey: "t3CodeAgentsMaxInRecents"); notify() }
    }

    /// Threads you marked as read in MiyuCast, by item id. Local only; T3 Code is never written.
    static var t3CodeAgentReadMarks: [String: AgentReadMark] {
        get {
            guard let data = defaults.data(forKey: "t3CodeAgentReadMarks") else { return [:] }
            return (try? JSONDecoder().decode([String: AgentReadMark].self, from: data)) ?? [:]
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "t3CodeAgentReadMarks") }
    }

    // MARK: - App Catalog

    static var customAppFolders: [String] {
        get { defaults.stringArray(forKey: "customAppFolders") ?? [] }
        set { defaults.set(newValue, forKey: "customAppFolders"); notify() }
    }
}
