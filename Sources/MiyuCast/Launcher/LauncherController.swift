import AppKit
import MiyuCore

/// The launcher window: turns what is typed into the result list.
/// Keyboard handling is in LauncherController+Keyboard.swift.
final class LauncherController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    let panel = LauncherPanel()
    private(set) var theme: ThemeRenderer
    let root: LauncherRootView
    let field: SearchField
    let list: ResultsView
    /// Behind-window blur for themes that use it (hidden otherwise); sized to the painted part.
    private let blur = NSVisualEffectView()
    let preview = PreviewController()
    let engine: SearchEngine
    private let files = FileSearcher()
    private var fileTimer: Timer?
    private(set) var query = Query("")
    private var mainItems: [Item] = []
    private var fileItems: [Item] = []
    private var tailItems: [Item] = []
    private var lastMicros: Double = 0
    private var resultCount = 0
    /// Diagnostics keep the window open while it is not key.
    var keepOpenOnResign = false
    /// Set once the user types or moves through the results. Until then a "Tema: …" row that
    /// merely comes first (in "most used", e.g. right after picking a theme) does not change the look.
    private(set) var browsing = false
    var onHide: (() -> Void)?

    /// Spotlight is only asked after a short pause in typing.
    static let fileSearchDelay: TimeInterval = 0.08
    static let maxListedRows = 60

    init(engine: SearchEngine) {
        self.engine = engine
        theme = Appearance.theme
        let frame = NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.maxHeight)
        root = LauncherRootView(frame: frame, theme: theme)
        field = SearchField(theme: theme)
        list = ResultsView(theme: theme)
        super.init()
        let container = NSView(frame: frame)
        blur.blendingMode = .behindWindow
        blur.state = .active
        container.addSubview(blur)
        root.autoresizingMask = [.width, .height]
        container.addSubview(root)
        panel.contentView = container
        configureWindow(for: theme)
        root.addSubview(list)
        root.addSubview(field)
        field.delegate = self
        panel.delegate = self
        panel.keyHandler = { [weak self] in self?.handleKey($0) ?? false }
        list.onOpen = { [weak self] in self?.open($0, reveal: false) }
        list.onSelectionChange = { [weak self] in self?.selectionChanged() }
        list.onUserSelect = { [weak self] in self?.browsing = true }
        list.onContextMenu = { [weak self] in self?.contextMenu(for: $0) }
        IconCache.shared.onLoad = { [weak self] in self?.list.needsDisplay = true }
        relayout()
    }

    var isVisible: Bool { panel.isVisible }

    func show() {
        browsing = false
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
        if Appearance.preview(nil) { applyCurrentLook() }   // stop previewing a theme
        preview.hide()
        panel.orderOut(nil)
        files.cancel()
        fileTimer?.invalidate()
        engine.frecency.saveIfNeeded()
        list.rows = []
        onHide?()
    }

    /// Moves the selection on the user's behalf (arrows, ⌃N/⌃P…).
    func browse(_ d: Int) {
        browsing = true
        list.move(d)
    }

    private func positionOnActiveScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        let topY = vf.maxY - vf.height * 0.18
        panel.setFrameOrigin(NSPoint(x: vf.midX - Metrics.width / 2, y: topY - Metrics.maxHeight))
    }

    func windowDidResignKey(_ notification: Notification) {
        if !keepOpenOnResign { hide() }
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
        if !text.isEmpty { browsing = true }
        query = Query(text)
        fileItems = []
        tailItems = []
        files.cancel()
        fileTimer?.invalidate()

        let t0 = DispatchTime.now().uptimeNanoseconds
        mainItems = query.isEmpty ? engine.recents(Metrics.maxRows) : engine.rank(query)
        lastMicros = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1000

        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            if let calc = QuickResults.calculation(trimmed) { mainItems.insert(calc, at: 0) }
            if let link = QuickResults.link(trimmed) { mainItems.insert(link, at: 0) }
            tailItems = [QuickResults.webSearch(trimmed)]
            if trimmed.count >= 2 { scheduleFileSearch(trimmed) }
        }
        publish(keepSelection: false)
    }

    private func scheduleFileSearch(_ text: String) {
        fileTimer = Timer.scheduledTimer(withTimeInterval: Self.fileSearchDelay, repeats: false) { [weak self] _ in
            self?.files.search(text) { [weak self] found in
                guard let self else { return }
                self.fileItems = found
                self.publish(keepSelection: true)
            }
        }
    }

    private func publish(keepSelection: Bool) {
        // Remembered files, links and searches are already in the main results: drop the
        // copies Spotlight and the quick results bring.
        var seen = Set<String>()
        let all = (mainItems + fileItems + tailItems).filter { seen.insert($0.id).inserted }
        let tailIDs = Set(tailItems.map(\.id))
        resultCount = all.filter { !tailIDs.contains($0.id) }.count
        let previous = list.selected
        list.rows = all.prefix(Self.maxListedRows).map { .init(item: $0, highlight: engine.highlight(query, $0)) }
        if keepSelection { list.selected = min(previous, max(0, list.rows.count - 1)) }
        root.status = statusText()
        updateForgetHint()
        relayout()
    }

    private func statusText() -> String {
        let n = resultCount
        if query.isEmpty { return n == 0 ? "Escribe para buscar" : "Lo que más usas" }
        let speed = lastMicros < 1000 ? String(format: "%.0f µs", lastMicros) : String(format: "%.1f ms", lastMicros / 1000)
        return "\(n) resultado\(n == 1 ? "" : "s") · \(speed)"
    }

    var selectedItem: Item? {
        list.selected < list.rows.count ? list.rows[list.selected].item : nil
    }

    private func selectionChanged() {
        updatePreview()
        updateForgetHint()
    }

    private func updateForgetHint() {
        root.showsForgetHint = query.isEmpty && selectedItem.map(engine.hasHistory) == true
    }

    /// Shows the side preview when the selected result is an image, PDF or video.
    func updatePreview() {
        guard panel.isVisible, let item = selectedItem else { preview.hide(); return }
        // Browsing "Tema: …" / "Vista …" results shows that look in this same window.
        if Appearance.preview(browsing ? Self.appearancePreview(for: item) : nil) { applyCurrentLook() }
        if item.kind == .file, let path = item.path, PreviewController.canPreview(path) {
            preview.show(path: path, beside: panel, topY: panel.frame.maxY)
        } else {
            preview.hide()
        }
    }

    /// The settings a "Tema: …" or "Vista …" command would apply, or nil for other results.
    static func appearancePreview(for item: Item) -> Appearance.Settings? {
        var s = Appearance.savedSettings
        if item.id.hasPrefix("theme:"), let id = ThemeID(rawValue: String(item.id.dropFirst(6))) {
            s.theme = id
        } else if item.id.hasPrefix("density:"), let d = Density(rawValue: String(item.id.dropFirst(8))) {
            s.density = d
        } else {
            return nil
        }
        return s
    }

    private func relayout() {
        let before = root.contentHeight
        let h = LauncherLayout.apply(root: root, list: list, field: field)
        let changed = before != h
        // The container is not flipped: the painted top part starts at maxHeight - h.
        blur.frame = NSRect(x: 0, y: Metrics.maxHeight - h, width: Metrics.width, height: h)
        if changed { root.needsDisplay = true; panel.invalidateShadow() }
    }

    private func configureWindow(for t: ThemeRenderer) {
        panel.appearance = t.appearance
        if let material = t.blurMaterial, t.usesBlur {
            blur.material = material
            blur.appearance = t.appearance
            blur.maskImage = Self.roundedMask(radius: t.cornerRadius)
            blur.isHidden = false
        } else {
            blur.isHidden = true
        }
    }

    /// Redraws this same window with the look in effect (a previewed theme, or back to the
    /// saved one): views, field, blur and window height, keeping the top edge and the text.
    private func applyCurrentLook() {
        let t = Appearance.theme
        guard t !== theme else { return }
        theme = t
        root.theme = t
        list.theme = t
        field.apply(t)
        configureWindow(for: t)
        let top = panel.frame.maxY
        panel.setFrame(NSRect(x: panel.frame.minX, y: top - Metrics.maxHeight, width: Metrics.width, height: Metrics.maxHeight),
                       display: false)
        relayout()
        root.needsDisplay = true
        panel.invalidateShadow()
        if field.currentEditor() != nil {   // restart editing so the field editor takes the new font
            let sel = field.currentEditor()?.selectedRange
            panel.makeFirstResponder(nil)
            panel.makeFirstResponder(field)
            if let sel { field.currentEditor()?.selectedRange = sel }
        }
    }

    /// Stretchable rounded-rect mask for the blur view.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let img = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { r in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        img.resizingMode = .stretch
        return img
    }

    // MARK: - Acting on results

    func open(_ index: Int, reveal: Bool) {
        guard index >= 0, index < list.rows.count else { return }
        let item = list.rows[index].item
        engine.record(item, query: query.normalized)
        hide()
        ItemActions.perform(item, reveal: reveal)
    }

    /// Removes the result from "most used" and forgets what was learned about it. It stays
    /// searchable (apps, commands); remembered files and searches leave the instant results.
    func forget(_ index: Int) {
        guard index >= 0, index < list.rows.count else { return }
        let item = list.rows[index].item
        guard engine.hasHistory(item) else { root.status = "No está en lo más usado"; return }
        engine.forget(item)
        queryChanged()
        list.selected = min(index, max(0, list.rows.count - 1))
        root.status = "Quitado ✓"
    }

    private func contextMenu(for index: Int) -> NSMenu {
        let item = list.rows[index].item
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem("Abrir") { [weak self] in self?.open(index, reveal: false) })
        if item.path != nil {
            menu.addItem(ClosureMenuItem("Mostrar en Finder") { [weak self] in self?.open(index, reveal: true) })
        }
        menu.addItem(ClosureMenuItem(item.path != nil ? "Copiar ruta" : "Copiar") { [weak self] in
            self?.list.selected = index
            self?.copySelection()
        })
        menu.addItem(.separator())
        let forget = ClosureMenuItem("Quitar de lo más usado") { [weak self] in self?.forget(index) }
        forget.isEnabled = engine.hasHistory(item)
        menu.autoenablesItems = false
        menu.addItem(forget)
        return menu
    }

    func copySelection() {
        guard let item = selectedItem else { return }
        ItemActions.copy(ItemActions.copyText(for: item))
        root.status = "Copiado ✓"
    }
}
