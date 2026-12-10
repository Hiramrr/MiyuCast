import AppKit

/// Borderless themed window that accepts keyboard focus cleanly for Settings.
private final class SettingsWindow: NSWindow {
    var keyHandler: ((NSEvent) -> Bool)?

    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let h = keyHandler, h(event) { return }
        super.sendEvent(event)
    }
}

/// Manages the high-density MiyuCast Preferences window.
/// Created lazily on demand and released when closed to keep idle memory footprint at zero.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let context: SettingsContext
    private let window: SettingsWindow
    private let container: NSView
    let root: SettingsRootView
    private let blur = BlurBackground()
    private var theme: ThemeRenderer
    private var appearanceObserver: NSObjectProtocol?
    private var prefsObserver: NSObjectProtocol?

    private(set) var currentSection: SettingsSection = .general
    private var filterText: String = ""
    private var history: [SettingsSection] = [.general]
    private var historyIndex: Int = 0
    var onClose: (() -> Void)?

    init(context: SettingsContext, initialSection: SettingsSection = .general) {
        self.context = context
        self.currentSection = initialSection
        self.history = [initialSection]
        self.historyIndex = 0
        self.theme = Appearance.theme

        let size = SettingsRootView.windowSize
        let frame = NSRect(origin: .zero, size: size)
        window = SettingsWindow(size: size)
        container = NSView(frame: frame)
        root = SettingsRootView(frame: frame, theme: theme)
        super.init()

        root.autoresizingMask = [.width, .height]
        container.addSubview(root)
        window.contentView = container
        window.appearance = theme.appearance
        window.delegate = self
        blur.configure(for: theme, in: container, below: root)
        blur.fit(height: size.height, width: size.width, windowHeight: size.height)

        bindEvents()
        SettingsDetailBuilder.resetScrollMemory()
        refreshAll()

        appearanceObserver = NotificationCenter.default.addObserver(
            forName: Appearance.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            self?.applyCurrentTheme()
        }
        prefsObserver = NotificationCenter.default.addObserver(
            forName: Preferences.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshAll()
        }
    }

    deinit {
        if let appearanceObserver { NotificationCenter.default.removeObserver(appearanceObserver) }
        if let prefsObserver { NotificationCenter.default.removeObserver(prefsObserver) }
    }

    var isVisible: Bool { window.isVisible }

    func show(section: SettingsSection? = nil) {
        if let section, section != currentSection {
            selectSection(section, recordHistory: true)
        } else {
            refreshAll()
        }
        if !window.isVisible {
            centerOnActiveScreen()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func prepareForSnapshot(section: SettingsSection) {
        currentSection = section
        history = [section]
        historyIndex = 0
        applyCurrentTheme()
        refreshAll()
        window.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        window.orderFrontRegardless()
        root.display()
    }

    func closeWindow() {
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    private func centerOnActiveScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return }
        let s = SettingsRootView.windowSize
        let origin = NSPoint(
            x: (vf.midX - s.width / 2).rounded(),
            y: (vf.midY - s.height / 2 + 24).rounded()
        )
        window.setFrameOrigin(origin)
    }

    // MARK: - Wiring

    private func bindEvents() {
        root.onClose = { [weak self] in self?.closeWindow() }
        root.onMinimize = { [weak self] in self?.window.miniaturize(nil) }
        root.onBack = { [weak self] in self?.goBack() }
        root.onForward = { [weak self] in self?.goForward() }
        root.onShowAll = { [weak self] in
            guard let self else { return }
            self.filterText = ""
            self.root.filterField.stringValue = ""
            self.root.showingHelp = false
            self.selectSection(.general, recordHistory: true)
        }
        root.onFilterChanged = { [weak self] text in
            guard let self else { return }
            self.filterText = text
            let matches = SettingsSection.allCases.filter { $0.matches(filter: text) }
            if let first = matches.first, !matches.contains(self.currentSection) {
                self.currentSection = first
            }
            self.refreshAll()
        }
        root.onIdentityAction = { [weak self] in
            self?.context.onOpenLauncher()
        }
        root.onToggleLock = { [weak self] in
            guard let self else { return }
            self.root.isLocked.toggle()
            self.refreshDetail()
        }

        root.masterList.onSelect = { [weak self] raw in
            guard let self, let section = SettingsSection(rawValue: raw) else { return }
            self.root.showingHelp = false
            self.selectSection(section, recordHistory: true)
        }
        root.masterList.onToggleCheck = { [weak self] raw, newState in
            guard let self, !self.root.isLocked, var section = SettingsSection(rawValue: raw) else { return }
            section.isEnabled = newState
            self.applySideEffects(for: section)
            self.refreshAll()
        }

        window.keyHandler = { [weak self] e in self?.handleKey(e) ?? false }
    }

    private func applySideEffects(for section: SettingsSection) {
        switch section {
        case .agents:
            context.agents.refresh(urgent: true)
            context.engine.reloadCommands()
        case .clipboard:
            context.clipboard.applyPreferences()
            context.engine.reloadCommands()
        case .commands, .settingsPanes:
            context.engine.reloadCommands()
        default:
            break
        }
    }

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = mods.contains(.command)
        let editingFilter = window.firstResponder == root.filterField.currentEditor()

        if cmd, let ch = e.charactersIgnoringModifiers?.lowercased() {
            if ch == "w" { closeWindow(); return true }
            if ch == "m" { window.miniaturize(nil); return true }
            if ch == "f" { window.makeFirstResponder(root.filterField); return true }
            if ch == "[" { goBack(); return true }
            if ch == "]" { goForward(); return true }
        }

        if e.keyCode == KeyCode.escape {
            if root.showingHelp {
                root.showingHelp = false
                return true
            }
            if !filterText.isEmpty {
                filterText = ""
                root.filterField.stringValue = ""
                refreshAll()
                return true
            }
            closeWindow()
            return true
        }

        if !editingFilter && (e.keyCode == KeyCode.down || e.keyCode == KeyCode.up) {
            let visible = visibleSections()
            guard let idx = visible.firstIndex(of: currentSection) else { return false }
            let next = e.keyCode == KeyCode.down ? min(visible.count - 1, idx + 1) : max(0, idx - 1)
            if next != idx {
                selectSection(visible[next], recordHistory: true)
            }
            return true
        }
        return false
    }

    // MARK: - Navigation & Refresh

    private func selectSection(_ section: SettingsSection, recordHistory: Bool) {
        if recordHistory && section != currentSection {
            if historyIndex < history.count - 1 {
                history.removeSubrange((historyIndex + 1)...)
            }
            history.append(section)
            historyIndex = history.count - 1
        }
        currentSection = section
        refreshAll()
    }

    private func goBack() {
        guard historyIndex > 0 else { return }
        historyIndex -= 1
        currentSection = history[historyIndex]
        refreshAll()
    }

    private func goForward() {
        guard historyIndex + 1 < history.count else { return }
        historyIndex += 1
        currentSection = history[historyIndex]
        refreshAll()
    }

    private func visibleSections() -> [SettingsSection] {
        let matched = SettingsSection.allCases.filter { $0.matches(filter: filterText) }
        return matched.isEmpty ? SettingsSection.allCases : matched
    }

    private func applyCurrentTheme() {
        let t = Appearance.theme
        theme = t
        root.theme = t
        window.appearance = t.appearance
        let s = SettingsRootView.windowSize
        blur.configure(for: t, in: container, below: root)
        blur.fit(height: s.height, width: s.width, windowHeight: s.height)
        refreshAll()
        window.invalidateShadow()
    }

    private func refreshAll() {
        let hk = HotKey.presets[Preferences.hotKeyPreset].shortTitle
        let cbHK = HotKey.clipboardPresets[Preferences.clipboardHotKeyPreset].shortTitle
        let saved = Appearance.savedSettings
        root.windowTitle = "Configuración — \(currentSection.title)"
        root.identityFieldText = "\(hk)  ·  Tema: \(saved.theme.name)"
        root.identitySubtitle = String(
            format: "Portapapeles: %@ · %d elementos en índice · %.1f MB\nUsa ⌘, desde el lanzador para abrir estas preferencias.",
            cbHK, context.engine.items.count, Memory.footprintMB()
        )
        root.setNavigationState(canBack: historyIndex > 0, canForward: historyIndex + 1 < history.count)

        let sections = visibleSections()
        root.masterList.rows = sections.map { s in
            ThemedInsetListView.Row(
                id: s.rawValue,
                title: s.title,
                checked: s.isToggleable ? s.isEnabled : nil,
                symbol: s.isToggleable ? nil : s.symbol,
                dimmed: !filterText.isEmpty && !s.matches(filter: filterText)
            )
        }
        root.masterList.selectedID = currentSection.rawValue
        refreshDetail()
    }

    private func refreshDetail() {
        let view = SettingsDetailBuilder.build(
            section: currentSection,
            size: root.detailHost.bounds.size,
            theme: theme,
            locked: root.isLocked,
            context: context,
            onMutate: { [weak self] in
                self?.refreshAll()
            }
        )
        root.setDetailView(view)
    }
}
