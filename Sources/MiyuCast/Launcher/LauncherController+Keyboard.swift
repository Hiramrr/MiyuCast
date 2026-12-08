import AppKit

/// Key codes used by the launcher (Carbon virtual key codes).
enum KeyCode {
    static let escape: UInt16 = 53
    static let down: UInt16 = 125
    static let up: UInt16 = 126
    static let enter: UInt16 = 36
    static let keypadEnter: UInt16 = 76
    static let pageDown: UInt16 = 121
    static let pageUp: UInt16 = 116
    static let delete: UInt16 = 51
}

extension LauncherController {
    /// Returns true when the key was consumed. Unhandled keys go to the search field.
    func handleKey(_ e: NSEvent) -> Bool {
        // Let input methods (accents, Japanese…) finish composing first.
        if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = mods.contains(.command), ctrl = mods.contains(.control), shift = mods.contains(.shift)
        switch e.keyCode {
        case KeyCode.escape:
            if !field.stringValue.isEmpty { setQuery("") } else { hide() }
            return true
        case KeyCode.down: browse(1); return true
        case KeyCode.up: browse(-1); return true
        case KeyCode.enter, KeyCode.keypadEnter:
            // A held ↩ must not open again in the launcher that comes back (e.g. after a theme change).
            if !e.isARepeat { open(list.selected, reveal: cmd) }
            return true
        case KeyCode.pageDown: browse(Metrics.maxRows); return true
        case KeyCode.pageUp: browse(-Metrics.maxRows); return true
        default: break
        }
        if ctrl, let ch = e.charactersIgnoringModifiers {   // emacs / vim style
            if ch == "n" || ch == "j" { browse(1); return true }
            if ch == "p" || ch == "k" { browse(-1); return true }
        }
        // ⌘⌫ removes the selected result from "most used". Only with an empty query: while
        // typing, ⌘⌫ keeps deleting the text as usual.
        if cmd, e.keyCode == KeyCode.delete, field.stringValue.isEmpty {
            forget(list.selected)
            return true
        }
        if cmd, let ch = e.charactersIgnoringModifiers?.lowercased() {
            if let d = Int(ch), d >= 1, d <= 9 { if !e.isARepeat { open(list.top + d - 1, reveal: false) }; return true }
            if ch == "c" && shift { copySelection(); return true }
            if ch == "w" || ch == "q" { hide(); return true }
        }
        return false
    }
}
