import AppKit

/// Keyboard shortcuts of the launcher (see the table in README.md).
extension LauncherController {
    /// Returns true when the key was consumed. Unhandled keys go to the search field.
    func handleKey(_ e: NSEvent) -> Bool {
        // Let input methods (accents, Japanese…) finish composing first.
        if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = mods.contains(.command), ctrl = mods.contains(.control), shift = mods.contains(.shift), opt = mods.contains(.option)
        if usesGrid, handleGridKey(e, cmd: cmd, ctrl: ctrl) { return true }
        if showsArticles, handleArticlesKey(e, cmd: cmd, ctrl: ctrl) { return true }
        switch e.keyCode {
        case KeyCode.tab:
            if mode == .search { completeSelection() }
            return true
        case KeyCode.escape:
            if !field.stringValue.isEmpty {
                setQuery("")
            } else if mode == .clipboard(returnToSearch: true) || mode == .agents(returnToSearch: true)
                        || mode == .apps(returnToSearch: true) {
                exitSubmodeToSearch()
            } else {
                hide()
            }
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
        // ⌘⌫ removes the selected result (clipboard entry in clipboard mode, or "most used" in search mode).
        // Only with an empty query so ⌘⌫ still deletes text while typing; ⌥⌫ deletes clipboard entries anytime.
        if e.keyCode == KeyCode.delete {
            // ⌘⌫ marks the selected agent as read (⌘⇧⌫: every agent in Recents).
            if cmd, selectedItem?.kind == .agent, field.stringValue.isEmpty || isAgentsMode {
                if shift { markAllAgentsRead() } else if let item = selectedItem { markAgentRead(item) }
                return true
            }
            if isClipboardMode && ((cmd && field.stringValue.isEmpty) || (opt && cmd)) {
                deleteClipboardSelection()
                return true
            }
            if cmd && mode == .search && field.stringValue.isEmpty {
                forget(list.selected)
                return true
            }
        }
        if cmd, let ch = e.charactersIgnoringModifiers?.lowercased() {
            // ⌘1 opens the app grid from the search, like Spotlight; ⌘2…⌘9 open results 2…9.
            if ch == "1", mode == .search { if !e.isARepeat { showApps(returnToSearch: true) }; return true }
            if let d = Int(ch), d >= 1, d <= 9 { if !e.isARepeat { open(list.top + d - 1, reveal: false) }; return true }
            if isClipboardMode && ch == "p" { togglePinClipboardSelection(); return true }
            if ch == "r", isAgentsMode || (selectedItem?.kind == .agent) {
                refreshAgentsNow()
                return true
            }
            if ch == "c" && shift { copySelection(); return true }
            // Smart ⌘C: when no text is highlighted in the search box, copy the selected result.
            if ch == "c", !shift, (field.currentEditor()?.selectedRange.length ?? 0) == 0, selectedItem != nil {
                copySelection()
                return true
            }
            if ch == "," {
                hide()
                engine.onOpenSettings?()
                return true
            }
            if ch == "w" || ch == "q" { hide(); return true }
        }
        return false
    }
}
