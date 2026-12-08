import AppKit
import MiyuCore

/// The launcher window: turns what is typed into the result list.
/// Keyboard handling is in LauncherController+Keyboard.swift.
final class LauncherController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    let panel = LauncherPanel()
    let root: AquaRootView
    let field: AquaSearchField
    let list: ResultsView
    let preview = PreviewController()
    let engine: SearchEngine
    private let files = FileSearcher()
    private var fileTimer: Timer?
    private(set) var query = Query("")
    private var mainItems: [Item] = []
    private var fileItems: [Item] = []
    private var tailItems: [Item] = []
    private var lastMicros: Double = 0
    /// Diagnostics keep the window open while it is not key.
    var keepOpenOnResign = false
    var onHide: (() -> Void)?

    /// Spotlight is only asked after a short pause in typing.
    static let fileSearchDelay: TimeInterval = 0.08
    static let maxListedRows = 60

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
        let all = mainItems + fileItems + tailItems
        let previous = list.selected
        list.rows = all.prefix(Self.maxListedRows).map { .init(item: $0, highlight: engine.highlight(query, $0)) }
        if keepSelection { list.selected = min(previous, max(0, list.rows.count - 1)) }
        root.status = statusText()
        relayout()
    }

    private func statusText() -> String {
        let n = mainItems.count + fileItems.count
        if query.isEmpty { return n == 0 ? "Escribe para buscar" : "Recientes" }
        let speed = lastMicros < 1000 ? String(format: "%.0f µs", lastMicros) : String(format: "%.1f ms", lastMicros / 1000)
        return "\(n) resultado\(n == 1 ? "" : "s") · \(speed)"
    }

    var selectedItem: Item? {
        list.selected < list.rows.count ? list.rows[list.selected].item : nil
    }

    /// Shows the side preview when the selected result is an image, PDF or video.
    func updatePreview() {
        guard panel.isVisible, let item = selectedItem, item.kind == .file,
              let path = item.path, PreviewController.canPreview(path) else { preview.hide(); return }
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

    // MARK: - Acting on results

    func open(_ index: Int, reveal: Bool) {
        guard index >= 0, index < list.rows.count else { return }
        let item = list.rows[index].item
        if item.kind.remembers { engine.frecency.record(id: item.id, query: query.normalized) }
        hide()
        ItemActions.perform(item, reveal: reveal)
    }

    func copySelection() {
        guard let item = selectedItem else { return }
        ItemActions.copy(ItemActions.copyText(for: item))
        root.status = "Copiado ✓"
    }
}
