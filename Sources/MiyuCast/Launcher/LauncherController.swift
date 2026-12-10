import AppKit
import MiyuCore

/// The launcher window: shows what `SearchSession` finds for the typed text, the side preview of
/// the selected file and, while browsing "Tema: …" results, that look in this same window.
/// Keys are in LauncherController+Keyboard.swift; opening, copying and forgetting results in
/// LauncherController+Actions.swift.
final class LauncherController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    enum Mode: Equatable {
        case search
        case clipboard(returnToSearch: Bool)
        case agents(returnToSearch: Bool)
        /// Every installed app as a grid of icons (`AppGridView`).
        case apps(returnToSearch: Bool)
    }

    let panel = LauncherPanel()
    private(set) var theme: ThemeRenderer
    let root: LauncherRootView
    let field: SearchField
    let list: ResultsView
    let grid: AppGridView
    let articles: ArticleListView
    private let container: NSView
    private let blur = BlurBackground()
    /// Side preview panel (created lazily only when a previewable file, clipboard item or agent is selected).
    private(set) var preview: PreviewController?
    let search: SearchSession
    let clipboard: ClipboardStore
    let agents: AgentMonitor
    var engine: SearchEngine { search.engine }
    var query: Query {
        if isClipboardMode { return clipboardQuery }
        if isAgentsMode { return agentsQuery }
        if isAppsMode { return appsQuery }
        return search.query
    }
    private(set) var mode: Mode = .search
    private(set) var clipboardQuery = Query("")
    private(set) var agentsQuery = Query("")
    private(set) var appsQuery = Query("")
    private var lastSearchResults: SearchSession.Results?
    var isClipboardMode: Bool {
        if case .clipboard = mode { return true }
        return false
    }
    var isAgentsMode: Bool {
        if case .agents = mode { return true }
        return false
    }
    var isAppsMode: Bool {
        if case .apps = mode { return true }
        return false
    }
    /// Clipboard, agents or apps: modes with their own list and their own esc ("Volver").
    var isSubmode: Bool { mode != .search }
    /// The search shows pictures (`!imagen …`) in the grid instead of the list.
    private(set) var showsGallery = false
    /// The app grid or the picture gallery is on screen instead of the list.
    var usesGrid: Bool { isAppsMode || showsGallery }
    /// `!wiki …`: Wikipedia's articles, the selected one opened up, instead of the list.
    private(set) var showsArticles = false
    /// What takes the list's place, if anything.
    private var areaView: ListAreaView? { usesGrid ? grid : showsArticles ? articles : nil }
    /// Diagnostics keep the window open while it is not key.
    var keepOpenOnResign = false
    /// Set once the user types or moves through the results. Until then a "Tema: …" row that
    /// merely comes first (in "most used", e.g. right after picking a theme) does not change the look.
    private(set) var browsing = false
    private var toastTimer: Timer?
    var onHide: (() -> Void)?

    init(engine: SearchEngine, clipboard: ClipboardStore, agents: AgentMonitor) {
        search = SearchSession(engine: engine)
        self.clipboard = clipboard
        self.agents = agents
        theme = Appearance.theme
        let frame = NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.maxHeight)
        container = NSView(frame: frame)
        root = LauncherRootView(frame: frame, theme: theme)
        field = SearchField(theme: theme)
        list = ResultsView(theme: theme)
        grid = AppGridView(theme: theme)
        articles = ArticleListView(theme: theme)
        super.init()
        root.autoresizingMask = [.width, .height]
        container.addSubview(root)
        panel.contentView = container
        panel.appearance = theme.appearance
        blur.configure(for: theme, in: container, below: root)
        root.addSubview(list)
        grid.isHidden = true
        root.addSubview(grid)
        articles.isHidden = true
        root.addSubview(articles)
        root.addSubview(field)
        field.delegate = self
        panel.delegate = self
        panel.keyHandler = { [weak self] in self?.handleKey($0) ?? false }
        search.onResults = { [weak self] in self?.present($0) }
        // Back from Google's check: the launcher comes back with the pictures that were asked for.
        search.onWebVerified = { [weak self] text in
            guard let self, !text.isEmpty else { return }
            self.show()
            self.setQuery(text)
        }
        list.onOpen = { [weak self] in self?.open($0, reveal: false) }
        list.onSelectionChange = { [weak self] in self?.selectionChanged() }
        list.onUserSelect = { [weak self] in self?.browsing = true }
        list.onContextMenu = { [weak self] in self?.contextMenu(for: $0) }
        list.onPreferredHeightChange = { [weak self] in self?.relayout() }
        grid.onOpen = { [weak self] in self?.open($0, reveal: false) }
        grid.onSelectionChange = { [weak self] in self?.selectionChanged() }
        grid.onContextMenu = { [weak self] in self?.contextMenu(for: $0, index: self?.grid.selected ?? 0) }
        articles.onOpen = { [weak self] in self?.open($0, reveal: false) }
        articles.onSelectionChange = { [weak self] in self?.selectionChanged(); self?.relayout() }
        articles.onContextMenu = { [weak self] in self?.contextMenu(for: $0, index: self?.articles.selected ?? 0) }
        articles.body = { [weak self] item in
            switch self?.search.webDetail(for: item.id) {
            case .article(let text, let image)?: return ArticleListView.Body(image: image, text: text)
            case .definition(let text, let dictionary)?: return ArticleListView.Body(image: nil, text: text, source: dictionary)
            default: return nil
            }
        }
        IconCache.shared.onLoad = { [weak self] in
            self?.list.needsDisplay = true
            self?.grid.needsDisplay = true
            self?.articles.needsDisplay = true
        }
        clipboard.onChange = { [weak self] in self?.clipboardDidChange() }
        agents.onChange = { [weak self] in self?.agentsDidChange() }
        relayout()
    }

    // MARK: - Window

    func close() {
        toastTimer?.invalidate()
        toastTimer = nil
        agents.stopPolling()
        preview?.close()
        preview = nil
        panel.close()
        IconCache.shared.onLoad = nil
        clipboard.onChange = nil
        agents.onChange = nil
    }

    var isVisible: Bool { panel.isVisible }

    func show() {
        mode = .search
        showsGallery = false
        showsArticles = false
        articles.clear()
        grid.clear()
        grid.isHidden = true
        root.placeholderOverride = nil
        browsing = false
        refreshRunningApps()
        engine.rescan()
        agents.refresh(urgent: true)
        agents.startPolling()
        field.stringValue = ""
        queryChanged()
        if !panel.isVisible { positionOnActiveScreen() }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        updatePreview()
    }

    func showClipboard(returnToSearch: Bool = false) {
        clipboard.pollNow()
        agents.stopPolling()
        mode = .clipboard(returnToSearch: returnToSearch)
        root.placeholderOverride = "Buscar en el portapapeles…"
        browsing = false
        if Appearance.preview(nil) { applyCurrentLook() }
        search.cancel()
        field.stringValue = ""
        queryChanged()
        if !panel.isVisible { positionOnActiveScreen() }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        updatePreview()
    }

    func showAgents(returnToSearch: Bool = false) {
        agents.refresh(urgent: true)
        agents.startPolling()
        mode = .agents(returnToSearch: returnToSearch)
        root.placeholderOverride = "Buscar hilos de T3 Code…"
        browsing = false
        if Appearance.preview(nil) { applyCurrentLook() }
        search.cancel()
        field.stringValue = ""
        queryChanged()
        if !panel.isVisible { positionOnActiveScreen() }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        updatePreview()
    }

    /// The app library: every installed app as a grid, filtered as you type. `present: false`
    /// switches the window to it without ordering it front (snapshots).
    func showApps(returnToSearch: Bool = false, present: Bool = true) {
        agents.stopPolling()
        mode = .apps(returnToSearch: returnToSearch)
        showsGallery = false
        showsArticles = false
        articles.clear()
        grid.style = .apps
        root.placeholderOverride = "Buscar apps…"
        browsing = false
        refreshRunningApps()
        engine.rescan()
        if Appearance.preview(nil) { applyCurrentLook() }
        search.cancel()
        list.clear()
        field.stringValue = ""
        queryChanged()
        if present {
            if !panel.isVisible { positionOnActiveScreen() }
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(field)
        }
        updatePreview()
    }

    func exitSubmodeToSearch() {
        mode = .search
        showsGallery = false
        showsArticles = false
        articles.clear()
        grid.clear()
        grid.isHidden = true
        root.placeholderOverride = nil
        browsing = false
        refreshRunningApps()
        agents.refresh(urgent: true)
        agents.startPolling()
        field.stringValue = ""
        queryChanged()
        updatePreview()
    }

    func hide() {
        guard panel.isVisible else { return }
        toastTimer?.invalidate()
        toastTimer = nil
        agents.stopPolling()
        preview?.hide()
        panel.orderOut(nil)
        if Appearance.preview(nil) { applyCurrentLook() }   // stop previewing a theme
        search.cancel()
        IconCache.shared.cancelPending()
        engine.frecency.saveIfNeeded()
        list.clear()
        grid.clear()
        showsGallery = false
        showsArticles = false
        articles.clear()
        list.statusColors = [:]
        lastSearchResults = nil
        mode = .search
        root.placeholderOverride = nil
        onHide?()
    }

    func refreshRunningApps() {
        guard Preferences.showRunningIndicator else {
            list.runningPaths = []
            grid.runningPaths = []
            return
        }
        var paths = Set<String>()
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
            guard let url = app.bundleURL else { continue }
            paths.insert(url.path)
            paths.insert(url.resolvingSymlinksInPath().path)
        }
        list.runningPaths = paths
        grid.runningPaths = paths
    }

    var toastTimerIsIdle: Bool { toastTimer == nil }

    func setAppsQuery(_ q: Query) { appsQuery = q }

    /// Shows a brief confirmation in the footer status area, then restores the normal status.
    func showStatusToast(_ message: String) {
        toastTimer?.invalidate()
        root.status = message
        let timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.toastTimer = nil
            self.root.status = self.currentStatusText
        }
        timer.tolerance = 0.2
        toastTimer = timer
    }

    private var currentStatusText: String {
        if isClipboardMode {
            return clipboardStatusText(matchedCount: list.rows.count, queryEmpty: clipboardQuery.isEmpty)
        }
        if isAgentsMode {
            return agentsStatusText(matchedCount: list.rows.count, queryEmpty: agentsQuery.isEmpty)
        }
        if isAppsMode {
            return appsStatusText(matchedCount: grid.items.count, queryEmpty: appsQuery.isEmpty)
        }
        if search.query.isEmpty, Preferences.t3CodeAgentsEnabled {
            let recentAgents = agents.recentsThreads(limit: Preferences.t3CodeAgentsMaxInRecents)
            if let summary = AgentThread.recentsStatusSummary(for: recentAgents) {
                return summary
            }
        }
        return search.statusText
    }

    private func positionOnActiveScreen() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let vf = screen.visibleFrame
        let topY = vf.maxY - vf.height * 0.18
        panel.setFrameOrigin(NSPoint(x: vf.midX - Metrics.width / 2, y: topY - Metrics.maxHeight))
    }

    func windowDidResignKey(_ notification: Notification) {
        if !keepOpenOnResign { hide() }
    }

    func relayout() {
        let before = root.contentHeight
        let area = areaView
        let h = LauncherLayout.apply(root: root, list: list, field: field, grid: area)
        if area !== grid { grid.isHidden = true }
        if area !== articles { articles.isHidden = true }
        list.skipsFirstShortcut = mode == .search
        blur.fit(height: h, width: Metrics.width, windowHeight: Metrics.maxHeight)
        if before != h { root.needsDisplay = true; panel.invalidateShadow() }
    }

    // MARK: - Searching

    func controlTextDidChange(_ obj: Notification) { queryChanged() }

    func setQuery(_ s: String) {
        field.stringValue = s
        if let ed = field.currentEditor() { ed.selectedRange = NSRange(location: (s as NSString).length, length: 0) }
        queryChanged()
    }

    /// Searches again for the text in the field (also after forgetting a result).
    func queryChanged() {
        toastTimer?.invalidate()
        toastTimer = nil
        let text = field.stringValue
        root.showsPlaceholder = text.isEmpty
        if !text.isEmpty { browsing = true }
        if isClipboardMode {
            updateClipboardResults(keepSelection: false)
        } else if isAgentsMode {
            updateAgentsResults(keepSelection: false)
        } else if isAppsMode {
            updateAppsResults(keepSelection: false)
        } else {
            search.update(text, recents: Metrics.maxRows)
        }
    }

    func updateClipboardResults(keepSelection: Bool) {
        let q = Query(field.stringValue)
        clipboardQuery = q
        let entries = clipboard.search(q)
        let now = Date()
        let items = entries.map { clipboard.makeItem(for: $0, now: now) }
        let nextSelected = keepSelection ? min(list.selected, max(0, items.count - 1)) : 0
        let highlighter: ((Item) -> Set<Int>)? = q.isEmpty ? nil : { [clipboard] item in
            clipboard.highlight(q, title: item.title)
        }
        list.statusColors = [:]
        list.setRows(items, selected: nextSelected, highlight: highlighter)
        if toastTimer == nil { root.status = clipboardStatusText(matchedCount: items.count, queryEmpty: q.isEmpty) }
        updateFooterHints()
        relayout()
    }

    func updateAgentsResults(keepSelection: Bool) {
        let q = Query(field.stringValue)
        agentsQuery = q
        let matched = agents.search(q)
        let now = Date()
        let items = matched.map { agents.makeItem(for: $0, now: now) }
        let nextSelected = keepSelection ? min(list.selected, max(0, items.count - 1)) : 0
        let highlighter: ((Item) -> Set<Int>)? = q.isEmpty ? nil : { [agents] item in
            agents.highlight(q, title: item.title)
        }
        list.statusColors = Dictionary(uniqueKeysWithValues: matched.map { ($0.id, AgentMonitor.statusColor(for: $0.status)) })
        list.setRows(items, selected: nextSelected, highlight: highlighter)
        if toastTimer == nil { root.status = agentsStatusText(matchedCount: items.count, queryEmpty: q.isEmpty) }
        updateFooterHints()
        relayout()
    }

    private func clipboardDidChange() {
        guard panel.isVisible, isClipboardMode else { return }
        updateClipboardResults(keepSelection: true)
    }

    private func agentsDidChange() {
        guard panel.isVisible else { return }
        if isAgentsMode {
            updateAgentsResults(keepSelection: true)
        } else if mode == .search && search.query.isEmpty, let results = lastSearchResults {
            presentRecentsWithAgents(results, keepSelection: true)
        }
    }

    private func clipboardStatusText(matchedCount: Int, queryEmpty: Bool) -> String {
        let total = clipboard.count
        if total == 0 { return "Portapapeles vacío" }
        if queryEmpty {
            return "Portapapeles · \(total) elemento\(total == 1 ? "" : "s")"
        }
        return "\(matchedCount) de \(total) en portapapeles"
    }

    private func agentsStatusText(matchedCount: Int, queryEmpty: Bool) -> String {
        let total = agents.threads.count
        if total == 0 { return "Sin hilos recientes de T3 Code" }
        if queryEmpty {
            let active = agents.recentsThreads(limit: total)
            if let summary = AgentThread.recentsStatusSummary(for: active) {
                return "T3 Code · \(summary)"
            }
            return "T3 Code · \(total) hilo\(total == 1 ? "" : "s")"
        }
        return "\(matchedCount) de \(total) en T3 Code"
    }

    private func present(_ results: SearchSession.Results) {
        guard mode == .search else { return }
        lastSearchResults = results
        if search.query.isEmpty {
            presentRecentsWithAgents(results, keepSelection: results.isUpdate)
            return
        }
        list.statusColors = [:]
        let nextSelected = results.isUpdate ? min(list.selected, max(0, results.items.count - 1)) : 0
        list.setRows(results.items, selected: nextSelected, highlight: search.highlighter)
        // "!imagen …": the pictures go in the grid, as a gallery.
        let wasGallery = showsGallery
        showsGallery = results.isGallery
        if showsGallery {
            grid.style = .gallery
            grid.setItems(results.items, selected: wasGallery && results.isUpdate ? grid.selected : 0)
        } else if wasGallery {
            grid.clear()
        }
        // "!wiki …": the articles, the selected one with its picture and first paragraphs.
        let wereArticles = showsArticles
        showsArticles = results.isArticles
        if showsArticles {
            articles.isSplit = results.isDictionary
            articles.setItems(results.items, selected: wereArticles && results.isUpdate ? articles.selected : 0)
        } else if wereArticles {
            articles.clear()
        }
        if toastTimer == nil { root.status = search.statusText }
        updateFooterHints()
        relayout()
    }

    private func presentRecentsWithAgents(_ results: SearchSession.Results, keepSelection: Bool) {
        if Preferences.t3CodeAgentsEnabled {
            let now = Date()
            let recentAgents = agents.recentsThreads(limit: Preferences.t3CodeAgentsMaxInRecents, now: now)
            if !recentAgents.isEmpty {
                let agentItems = recentAgents.map { agents.makeItem(for: $0, now: now) }
                let frequentCap = max(0, Metrics.maxRows - agentItems.count)
                let frequentItems = Array(results.items.prefix(frequentCap))
                let combined = agentItems + frequentItems
                var sections: [Int: String] = [0: "Agentes · T3 Code"]
                if !frequentItems.isEmpty {
                    sections[agentItems.count] = "Lo que más usas"
                }
                list.statusColors = Dictionary(uniqueKeysWithValues: recentAgents.map { ($0.id, AgentMonitor.statusColor(for: $0.status)) })
                let nextSelected = keepSelection ? min(list.selected, max(0, combined.count - 1)) : 0
                list.setRows(combined, selected: nextSelected, sections: sections, highlight: nil)
                if toastTimer == nil {
                    root.status = AgentThread.recentsStatusSummary(for: recentAgents) ?? search.statusText
                }
                updateFooterHints()
                relayout()
                return
            }
        }
        list.statusColors = [:]
        let nextSelected = keepSelection ? min(list.selected, max(0, results.items.count - 1)) : 0
        list.setRows(results.items, selected: nextSelected, highlight: search.highlighter)
        if toastTimer == nil { root.status = search.statusText }
        updateFooterHints()
        relayout()
    }

    // MARK: - Selection

    /// Moves the selection on the user's behalf (arrows, ⌃N/⌃P…).
    func browse(_ d: Int) {
        browsing = true
        list.move(d)
    }

    var selectedItem: Item? {
        if usesGrid { return grid.selectedItem }
        if showsArticles { return articles.selectedItem }
        return list.selected >= 0 && list.selected < list.rows.count ? list.rows[list.selected].item : nil
    }

    func selectionChanged() {
        updatePreview()
        updateFooterHints()
    }

    func updateFooterHints() {
        if isAppsMode {
            let esc = !field.stringValue.isEmpty ? "Limpiar" : mode == .apps(returnToSearch: true) ? "Volver" : "Cerrar"
            root.footerHints = selectedItem == nil ? [("esc", esc)]
                : [("↩", "Abrir"), ("⌘↩", "Finder"), ("← ↑ ↓ →", "Moverse"), ("esc", esc)]
            return
        }
        if isClipboardMode {
            let emptyField = field.stringValue.isEmpty
            let esc: String
            if !emptyField {
                esc = "Limpiar"
            } else if mode == .clipboard(returnToSearch: true) {
                esc = "Volver"
            } else {
                esc = "Cerrar"
            }
            guard let item = selectedItem, let entry = clipboard.entry(forItemID: item.id) else {
                root.footerHints = [("esc", esc)]
                return
            }
            let pinLabel = entry.pinned ? "Desfijar" : "Fijar"
            if entry.isImage {
                if emptyField {
                    root.footerHints = [("↩", "Copiar"), ("⌘↩", "Finder"), ("⌘⌫", "Borrar"), ("esc", esc)]
                } else {
                    root.footerHints = [("↩", "Copiar"), ("⌘↩", "Finder"), ("⌘P", pinLabel), ("esc", esc)]
                }
            } else if let text = entry.textValue, ClipboardEntry.looksLikeURL(text) {
                root.footerHints = [("↩", "Copiar"), ("⌘↩", "Abrir"), emptyField ? ("⌘⌫", "Borrar") : ("⌘P", pinLabel), ("esc", esc)]
            } else if emptyField {
                root.footerHints = [("↩", "Copiar"), ("⌘P", pinLabel), ("⌘⌫", "Borrar"), ("esc", esc)]
            } else {
                root.footerHints = [("↩", "Copiar"), ("⌘P", pinLabel), ("esc", esc)]
            }
            return
        }

        if isAgentsMode {
            let emptyField = field.stringValue.isEmpty
            let esc: String
            if !emptyField {
                esc = "Limpiar"
            } else if mode == .agents(returnToSearch: true) {
                esc = "Volver"
            } else {
                esc = "Cerrar"
            }
            guard let item = selectedItem else {
                root.footerHints = [("⌘R", "Actualizar"), ("esc", esc)]
                return
            }
            if item.path != nil {
                root.footerHints = [("↩", "Abrir T3 Code"), ("⌘↩", "Finder"), ("⌘⌫", "Leído"), ("esc", esc)]
            } else {
                root.footerHints = [("↩", "Abrir T3 Code"), ("⌘⌫", "Leído"), ("esc", esc)]
            }
            return
        }

        let esc = query.isEmpty ? "Cerrar" : "Limpiar"
        guard let item = selectedItem else {
            root.footerHints = [("esc", esc)]
            return
        }
        let canForget = query.isEmpty && engine.hasHistory(item)
        switch item.kind {
        case .calc:
            root.footerHints = [("↩", "Copiar"), ("Tab", "Encadenar"), ("esc", esc)]
        case .url:
            root.footerHints = [("↩", "Abrir enlace"), canForget ? ("⌘⌫", "Quitar") : ("⌘C", "Copiar URL"), ("esc", esc)]
        case .web where item.id.hasPrefix(QuickResults.bangHintPrefix):
            root.footerHints = [("↩", "Elegir"), ("Tab", "Completar"), ("esc", esc)]
        case .web where item.id.hasPrefix(WebLookup.dictionaryPrefix):
            root.footerHints = [("↩", "Abrir en Diccionario"), ("⌘C", "Copiar palabra"), ("↑ ↓", "Moverse"),
                                ("⇞ ⇟", "Desplazar"), ("esc", esc)]
        case .web where item.id.hasPrefix(WebLookup.idPrefix):
            if case .run = item.action {
                root.footerHints = [("↩", "Comprobar"), ("esc", esc)]
            } else {
                root.footerHints = showsGallery
                    ? [("↩", "Abrir página"), ("⌘C", "Copiar enlace"), ("← ↑ ↓ →", "Moverse"), ("esc", esc)]
                    : [("↩", "Abrir artículo"), ("⌘C", "Copiar enlace"), ("↑ ↓", "Moverse"), ("esc", esc)]
            }
        case .web:
            root.footerHints = [("↩", "Buscar"), canForget ? ("⌘⌫", "Quitar") : ("⌘C", "Copiar URL"), ("esc", esc)]
        case .folder:
            root.footerHints = [("↩", "Abrir"), ("Tab", "Explorar"), canForget ? ("⌘⌫", "Quitar") : ("⌘↩", "Finder"), ("esc", esc)]
        case .file, .app:
            root.footerHints = [("↩", "Abrir"), ("⌘↩", "Finder"), canForget ? ("⌘⌫", "Quitar") : ("⌘C", "Copiar ruta"), ("esc", esc)]
        case .command:
            root.footerHints = [("↩", "Ejecutar"), canForget ? ("⌘⌫", "Quitar") : ("⌘C", "Copiar"), ("esc", esc)]
        case .setting:
            root.footerHints = [("↩", "Abrir"), canForget ? ("⌘⌫", "Quitar") : ("⌘C", "Copiar"), ("esc", esc)]
        case .clipboardText, .clipboardImage:
            root.footerHints = [("↩", "Copiar"), ("esc", esc)]
        case .agent:
            root.footerHints = [("↩", "Abrir T3 Code"), item.path != nil ? ("⌘↩", "Finder") : ("⌘C", "Copiar"), ("⌘⌫", "Leído"), ("esc", esc)]
        }
    }

    /// Shows the side preview when the selected result is a previewable file, clipboard entry or agent,
    /// and the look of a selected "Tema: …" / "Vista …" result.
    func updatePreview() {
        guard panel.isVisible else { preview?.hide(); return }
        if isClipboardMode {
            guard Preferences.previewEnabled, let item = selectedItem, let entry = clipboard.entry(forItemID: item.id) else {
                preview?.hide()
                return
            }
            let p = preview ?? PreviewController()
            preview = p
            let title = ClipboardStore.previewTitle(for: entry)
            let info = ClipboardStore.previewInfo(for: entry)
            switch entry.content {
            case .image:
                if let path = clipboard.imagePath(for: entry) {
                    p.showImageFile(path: path, title: title, info: info, beside: panel, topY: panel.frame.maxY)
                } else {
                    p.hide()
                }
            case .text(let text):
                p.showText(text, key: entry.id, title: title, info: info, beside: panel, topY: panel.frame.maxY)
            }
            return
        }

        if let item = selectedItem, item.kind == .agent, let thread = agents.thread(forItemID: item.id) {
            if !isAgentsMode, Appearance.preview(nil) { applyCurrentLook() }
            guard Preferences.previewEnabled else { preview?.hide(); return }
            let p = preview ?? PreviewController()
            preview = p
            p.showAgent(thread, beside: panel, topY: panel.frame.maxY)
            return
        }

        if isAgentsMode || isAppsMode {
            preview?.hide()
            return
        }

        // "!imagen …" / "!wiki …": the picture bigger, or the article's first paragraphs.
        if let item = selectedItem, let detail = search.webDetail(for: item.id) {
            guard Preferences.previewEnabled else { preview?.hide(); return }
            let p = preview ?? PreviewController()
            preview = p
            switch detail {
            case .image(let path, let site):
                p.showImageFile(path: path, title: item.title, info: site, beside: panel, topY: panel.frame.maxY)
            case .article, .definition:
                p.hide()   // shown in the launcher itself, under its row or beside the list
            }
            return
        }

        let previewSettings = browsing ? selectedItem.flatMap(AppearanceCommands.settings(for:)) : nil
        if Appearance.preview(previewSettings) { applyCurrentLook() }
        if Preferences.previewEnabled, let item = selectedItem, item.kind == .file, let path = item.path, PreviewController.canPreview(path) {
            let p = preview ?? PreviewController()
            preview = p
            p.show(path: path, beside: panel, topY: panel.frame.maxY)
        } else {
            preview?.hide()
        }
    }

    // MARK: - Look

    /// Redraws this same window with the look in effect (a previewed theme, or back to the
    /// saved one): views, field, blur and window height, keeping the top edge and the text.
    private func applyCurrentLook() {
        let t = Appearance.theme
        guard t !== theme else { return }
        theme = t
        root.theme = t
        list.theme = t
        grid.theme = t
        articles.theme = t
        field.apply(t)
        panel.appearance = t.appearance
        blur.configure(for: t, in: container, below: root)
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
}
