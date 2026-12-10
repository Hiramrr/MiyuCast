import AppKit
import MiyuCore

/// What happens when a result is chosen.
enum ItemActions {
    static func perform(_ item: Item, reveal: Bool) {
        if reveal, let p = item.path {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)])
            return
        }
        switch item.action {
        case .openApp(let url):
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg)
        case .open(let url):
            NSWorkspace.shared.open(url)
        case .run(let f):
            f()
        case .copy(let s):
            copy(s)
        }
    }

    /// ⌘⇧C: the result of a calculation, the URL of a link, otherwise the path (or title).
    /// A dictionary entry (`dict://…`) copies its word.
    static func copyText(for item: Item) -> String {
        switch item.action {
        case .copy(let s): return s
        case .open(let u) where u.scheme == "dict": return item.title
        case .open(let u) where item.path == nil: return u.absoluteString
        default: return item.path ?? item.title
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
