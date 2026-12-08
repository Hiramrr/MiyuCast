import AppKit

final class LauncherController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    let panel = LauncherPanel()
    let root: AquaRootView
    let field: AquaSearchField
    let list: ResultsView
    let engine: SearchEngine
    private let files = FileSearcher()
    let preview = PreviewController()
    private var fileTimer: Timer?
    private var query = Query("")
    private var mainItems: [Item] = []
    private var fileItems: [Item] = []
    private var tailItems: [Item] = []
    private var lastMicros: Double = 0
    var keepOpenOnResign = false
    var onHide: (() -> Void)?

    init(engine: SearchEngine) {
        self.engine = engine
        root = AquaRootView(frame: NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.maxHeight))
        field = AquaSearchField(frame: .zero)
        list = ResultsView(frame: .zero)
        super.init()
        panel.contentView = root
        root.addSubview(list)
        root.addSubview(field)
        field.delegate = self
        panel.delegate = self
        panel.keyHandler = { [weak self] in self?.handleKey($0) ?? false }
        list.onOpen = { [weak self] in self?.open($0, reveal: false) }
        list.onSelectionChange = { [weak self] in self?.updatePreview() }
        IconCache.shared.onLoad = { [weak self] in self?.list.needsDisplay = true }
        relayout()
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() { isVisible ? hide() : show() }

    func show() {
        engine.rescan()
        field.stringValue = ""
        queryChanged()
        positionOnActiveScreen()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        updatePreview()
    }

    func hide() {
        guard panel.isVisible else { return }
        preview.hide()
        panel.orderOut(nil)
        files.cancel()
        fileTimer?.invalidate()
        engine.frecency.saveIfNeeded()
        list.rows = []
        onHide?()
    }

    private func positionOnActiveScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let topY = vf.maxY - vf.height * 0.18
        panel.setFrameOrigin(NSPoint(x: vf.midX - Metrics.width / 2, y: topY - Metrics.maxHeight))
    }

    // MARK: - Searching

    func controlTextDidChange(_ obj: Notification) { queryChanged() }

    func setQuery(_ s: String) {
        field.stringValue = s
        if let ed = field.currentEditor() { ed.selectedRange = NSRange(location: (s as NSString).length, length: 0) }
        queryChanged()
    }

    private func queryChanged() {
        let text = field.stringValue
        root.showsPlaceholder = text.isEmpty
        query = Query(text)
        fileItems = []
        tailItems = []
        files.cancel()
        fileTimer?.invalidate()

        let t0 = DispatchTime.now().uptimeNanoseconds
        if query.isEmpty {
            mainItems = engine.recents(Metrics.maxRows)
        } else {
            mainItems = engine.rank(query)
        }
        lastMicros = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000

        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            if let v = Calculator.evaluate(trimmed) {
                let res = Calculator.format(v)
                mainItems.insert(Item(id: "calc", title: "= \(res)", subtitle: "\(trimmed)  ·  ↩ copia el resultado", kind: .calc,
                                      icon: .orb(symbol: "plus.forwardslash.minus", color: .orange), action: .copy(res)), at: 0)
            }
            if let url = Self.urlLike(trimmed) {
                mainItems.insert(Item(id: "url", title: "Abrir \(url.absoluteString)", subtitle: "Navegador predeterminado", kind: .url,
                                      icon: .orb(symbol: "safari.fill", color: .teal), action: .open(url)), at: 0)
            }
            var comps = URLComponents(string: "https://www.google.com/search")!
            comps.queryItems = [URLQueryItem(name: "q", value: trimmed)]
            tailItems = [Item(id: "web", title: "Buscar «\(trimmed)» en Google", subtitle: "Web", kind: .web,
                              icon: .orb(symbol: "globe", color: .blue), action: .open(comps.url!))]
            if trimmed.count >= 2 {
                fileTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: false) { [weak self] _ in
                    guard let self else { return }
                    self.files.search(trimmed) { [weak self] found in
                        guard let self else { return }
                        self.fileItems = found
                        self.publish(keepSelection: true)
                    }
                }
            }
        }
        publish(keepSelection: false)
    }

    private static func urlLike(_ s: String) -> URL? {
        guard !s.contains(" "), s.count > 3 else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return URL(string: s) }
        let parts = s.split(separator: ".")
        guard parts.count >= 2, let tld = parts.last, (2...6).contains(tld.count), tld.allSatisfy(\.isLetter),
              !s.contains("/") || s.firstIndex(of: "/")! > s.firstIndex(of: ".")! else { return nil }
        return URL(string: "https://" + s)
    }

    private func publish(keepSelection: Bool) {
        let all = mainItems + fileItems + tailItems
        let previous = list.selected
        list.rows = all.prefix(60).map { .init(item: $0, highlight: engine.highlight(query, $0)) }
        if keepSelection { list.selected = min(previous, max(0, list.rows.count - 1)) }
        let n = mainItems.count + fileItems.count
        let speed = lastMicros < 1000 ? String(format: "%.0f µs", lastMicros) : String(format: "%.1f ms", lastMicros / 1000)
        root.status = query.isEmpty ? (n == 0 ? "Escribe para buscar" : "Recientes")
                                    : "\(n) resultado\(n == 1 ? "" : "s") · \(speed)"
        relayout()
    }

    /// Shows the side preview when the selected result is an image, PDF or video.
    func updatePreview() {
        guard panel.isVisible, list.selected < list.rows.count else { preview.hide(); return }
        let item = list.rows[list.selected].item
        guard item.kind == .file, let path = item.path, PreviewController.canPreview(path) else { preview.hide(); return }
        preview.show(path: path, beside: panel, topY: panel.frame.maxY)
    }

    private func relayout() {
        let rows = list.visibleCount
        let listH = CGFloat(rows) * Metrics.rowH
        let h = Metrics.titleH + Metrics.searchH + listH + Metrics.footerH
        let changed = root.contentHeight != h
        root.contentHeight = h
        list.frame = NSRect(x: 1, y: Metrics.titleH + Metrics.searchH, width: Metrics.width - 2, height: listH)
        list.isHidden = rows == 0
        let well = root.wellRect
        // The field fills the whole well; CenteredTextFieldCell centers the text line inside it.
        field.frame = NSRect(x: well.minX + 38, y: well.minY + 2, width: well.width - 52, height: well.height - 4)
        root.placeholderX = field.frame.minX + 2   // the field editor's line fragment padding
        if changed { root.needsDisplay = true; panel.invalidateShadow() }
    }

    // MARK: - Keyboard

    private func handleKey(_ e: NSEvent) -> Bool {
        if let tv = panel.firstResponder as? NSTextView, tv.hasMarkedText() { return false }
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = mods.contains(.command), ctrl = mods.contains(.control), shift = mods.contains(.shift)
        switch e.keyCode {
        case 53:   // esc
            if !field.stringValue.isEmpty { setQuery("") } else { hide() }
            return true
        case 125: list.move(1); return true                       // ↓
        case 126: list.move(-1); return true                      // ↑
        case 36, 76: open(list.selected, reveal: cmd); return true // ↩
        case 121: list.move(Metrics.maxRows); return true         // page down
        case 116: list.move(-Metrics.maxRows); return true        // page up
        default: break
        }
        if ctrl, let ch = e.charactersIgnoringModifiers {
            if ch == "n" || ch == "j" { list.move(1); return true }
            if ch == "p" || ch == "k" { list.move(-1); return true }
        }
        if cmd, let ch = e.charactersIgnoringModifiers?.lowercased() {
            if let d = Int(ch), d >= 1, d <= 9 { open(list.top + d - 1, reveal: false); return true }
            if ch == "c" && shift { copyPath(); return true }
            if ch == "w" || ch == "q" { hide(); return true }
        }
        return false
    }

    private func copyPath() {
        guard list.selected < list.rows.count else { return }
        let item = list.rows[list.selected].item
        let text: String
        switch item.action {
        case .copy(let s): text = s
        case .open(let u) where item.path == nil: text = u.absoluteString
        default: text = item.path ?? item.title
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        root.status = "Copiado ✓"
    }

    private func open(_ index: Int, reveal: Bool) {
        guard index >= 0, index < list.rows.count else { return }
        let item = list.rows[index].item
        if item.kind.remembers { engine.frecency.record(id: item.id, query: query.normalized) }
        hide()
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
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(s, forType: .string)
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if !keepOpenOnResign { hide() }
    }
}
