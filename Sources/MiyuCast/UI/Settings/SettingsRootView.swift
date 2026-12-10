import AppKit

/// Full high-density Settings window chrome & master-detail layout, modeled after
/// Mac OS X System Preferences (Sharing) and styled dynamically by the active `ThemeRenderer`.
final class SettingsRootView: NSView, NSTextFieldDelegate {
    static let windowSize = NSSize(width: 680, height: 544)
    static let toolbarHeight: CGFloat = 58
    static let identityHeight: CGFloat = 72
    static let bottomBarHeight: CGFloat = 40

    var theme: ThemeRenderer {
        didSet { applyTheme() }
    }
    var windowTitle: String = "Preferencias de MiyuCast" { didSet { needsDisplay = true } }
    var identityFieldText: String = "" { didSet { needsDisplay = true } }
    var identitySubtitle: String = "" { didSet { needsDisplay = true } }
    var isLocked: Bool = false {
        didSet {
            masterList.isEnabled = !isLocked
            needsDisplay = true
        }
    }
    var showingHelp: Bool = false {
        didSet {
            helpOverlay.isHidden = !showingHelp
            needsDisplay = true
        }
    }

    // Callbacks
    var onClose: (() -> Void)?
    var onMinimize: (() -> Void)?
    var onBack: (() -> Void)?
    var onForward: (() -> Void)?
    var onShowAll: (() -> Void)?
    var onFilterChanged: ((String) -> Void)?
    var onIdentityAction: (() -> Void)?
    var onToggleLock: (() -> Void)?

    // Exposed subviews
    let navBar: ThemedSegmentedBar
    let showAllButton: ThemedButton
    let filterField: NSTextField
    let identityButton: ThemedButton
    let masterList: ThemedInsetListView
    let detailHost: NSView
    let helpButton: ThemedButton
    private let helpOverlay: SettingsHelpOverlay

    private var hoveredTrafficLight: Int?
    /// The system's own window buttons, used by every theme except the retro ones (Aqua,
    /// Platinum), whose drawn lights are part of their period look.
    private let systemLights = SystemTrafficLights(frame: NSRect(origin: NSPoint(x: 12, y: 5), size: SystemTrafficLights.size))
    private var usesSystemLights: Bool {
        switch SettingsChrome.style(for: theme) {
        case .aqua, .platinum: return false
        default: return true
        }
    }
    private var tracking: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    init(frame: NSRect, theme: ThemeRenderer) {
        self.theme = theme
        navBar = ThemedSegmentedBar(
            frame: NSRect(x: 12, y: 29, width: 48, height: 22),
            theme: theme,
            segments: [
                .init(symbol: "chevron.left", isEnabled: false),
                .init(symbol: "chevron.right", isEnabled: false),
            ]
        )
        showAllButton = ThemedButton(
            frame: NSRect(x: 68, y: 29, width: 92, height: 22),
            theme: theme,
            title: "Mostrar todo"
        )
        filterField = NSTextField(frame: NSRect(x: frame.width - 156, y: 31, width: 136, height: 18))
        identityButton = ThemedButton(
            frame: NSRect(x: frame.width - 122, y: Self.toolbarHeight + 40, width: 104, height: 22),
            theme: theme,
            title: "Abrir lanzador"
        )
        let bodyTop = Self.toolbarHeight + Self.identityHeight
        let bodyH = frame.height - bodyTop - Self.bottomBarHeight
        masterList = ThemedInsetListView(
            frame: NSRect(x: 18, y: bodyTop + 14, width: 216, height: bodyH - 28),
            theme: theme,
            headerLeft: "Act.",
            headerRight: "Servicio"
        )
        masterList.rowHeight = 24
        masterList.usesStripes = false

        detailHost = FlippedHostView(frame: NSRect(x: 250, y: bodyTop + 14, width: frame.width - 268, height: bodyH - 28))
        helpButton = ThemedButton(
            frame: NSRect(x: frame.width - 36, y: frame.height - 31, width: 22, height: 22),
            theme: theme,
            title: "?",
            circular: true
        )
        helpOverlay = SettingsHelpOverlay(
            frame: NSRect(x: 18, y: bodyTop + 14, width: frame.width - 36, height: bodyH - 28),
            theme: theme
        )
        helpOverlay.isHidden = true

        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        configureFilterField()

        navBar.onSelect = { [weak self] idx in
            if idx == 0 { self?.onBack?() } else { self?.onForward?() }
        }
        showAllButton.onClick = { [weak self] in self?.onShowAll?() }
        identityButton.onClick = { [weak self] in self?.onIdentityAction?() }
        helpButton.onClick = { [weak self] in
            guard let self else { return }
            self.showingHelp.toggle()
        }
        helpOverlay.onDismiss = { [weak self] in self?.showingHelp = false }

        addSubview(navBar)
        addSubview(showAllButton)
        addSubview(filterField)
        addSubview(identityButton)
        addSubview(masterList)
        addSubview(detailHost)
        addSubview(helpButton)
        addSubview(helpOverlay)
        systemLights.onClose = { [weak self] in self?.onClose?() }
        systemLights.onMinimize = { [weak self] in self?.onMinimize?() }
        addSubview(systemLights)
        applyTheme()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func configureFilterField() {
        filterField.isBordered = false
        filterField.drawsBackground = false
        filterField.focusRingType = .none
        filterField.cell?.usesSingleLineMode = true
        filterField.cell?.isScrollable = true
        filterField.delegate = self
    }

    private func applyTheme() {
        systemLights.isHidden = !usesSystemLights
        navBar.theme = theme
        showAllButton.theme = theme
        identityButton.theme = theme
        masterList.theme = theme
        helpButton.theme = theme
        helpOverlay.theme = theme

        filterField.font = theme.font(11.5)
        if case .estudio = SettingsChrome.style(for: theme) {
            filterField.textColor = NSColor(hex: 0xF5F4F0)
            filterField.placeholderAttributedString = NSAttributedString(
                string: "Filtrar…",
                attributes: [.font: theme.font(11.5), .foregroundColor: NSColor(hex: 0x9BA0A8)]
            )
        } else {
            filterField.textColor = theme.palette.text
            filterField.placeholderAttributedString = NSAttributedString(
                string: "Filtrar…",
                attributes: [.font: theme.font(11.5), .foregroundColor: theme.palette.placeholder]
            )
        }
        needsDisplay = true
    }

    func setDetailView(_ view: NSView) {
        detailHost.subviews.forEach { $0.removeFromSuperview() }
        view.frame = detailHost.bounds
        detailHost.addSubview(view)
    }

    func setNavigationState(canBack: Bool, canForward: Bool) {
        navBar.segments = [
            .init(symbol: "chevron.left", isEnabled: canBack),
            .init(symbol: "chevron.right", isEnabled: canForward),
        ]
    }

    // MARK: - Geometry

    /// The drawn lights (retro themes only).
    private var trafficLightRects: [NSRect] {
        if usesSystemLights { return [] }
        if case .platinum = SettingsChrome.style(for: theme) {
            return [NSRect(x: 10, y: 5, width: 12, height: 12)]
        }
        return [
            NSRect(x: 12, y: 7, width: 12, height: 12),
            NSRect(x: 32, y: 7, width: 12, height: 12),
            NSRect(x: 52, y: 7, width: 12, height: 12),
        ]
    }

    private var searchWellRect: NSRect {
        NSRect(x: bounds.width - 180, y: 29, width: 162, height: 22)
    }

    private var identityFieldRect: NSRect {
        NSRect(x: 160, y: Self.toolbarHeight + 9, width: bounds.width - 178, height: 22)
    }

    private var lockHitRect: NSRect {
        NSRect(x: 14, y: bounds.height - Self.bottomBarHeight + 5, width: 340, height: 30)
    }

    // MARK: - Tracking & Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let topRect = NSRect(x: 0, y: 0, width: 84, height: 26)
        let area = NSTrackingArea(rect: topRect, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let hit = trafficLightRects.firstIndex { $0.insetBy(dx: -2, dy: -2).contains(p) }
        if hit != hoveredTrafficLight {
            hoveredTrafficLight = hit
            setNeedsDisplay(NSRect(x: 0, y: 0, width: 84, height: 26))
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredTrafficLight != nil {
            hoveredTrafficLight = nil
            setNeedsDisplay(NSRect(x: 0, y: 0, width: 84, height: 26))
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)

        // Traffic lights
        for (idx, rect) in trafficLightRects.enumerated() where rect.insetBy(dx: -2, dy: -2).contains(p) {
            if idx == 0 { onClose?() }
            else if idx == 1 { onMinimize?() }
            return
        }

        // Bottom lock button
        if lockHitRect.contains(p) {
            onToggleLock?()
            return
        }

        // Toolbar / titlebar drag
        if p.y < Self.toolbarHeight {
            window?.performDrag(with: event)
        }
    }

    // MARK: - Search Filter Delegate

    func controlTextDidChange(_ obj: Notification) {
        onFilterChanged?(filterField.stringValue)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds
        let rad = theme.cornerRadius
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: b, xRadius: rad, yRadius: rad).addClip()
        defer {
            NSGraphicsContext.restoreGraphicsState()
            theme.drawBorder(b)
        }

        // 1. Toolbar + Titlebar
        let toolbarRect = NSRect(x: 0, y: 0, width: b.width, height: Self.toolbarHeight)
        SettingsChrome.drawToolbarChrome(toolbarRect, theme: theme)

        // Window title
        let titleH: CGFloat = SettingsChrome.style(for: theme) == .platinum ? 22 : 25
        let titleAttrs: [NSAttributedString.Key: Any]
        switch SettingsChrome.style(for: theme) {
        case .aqua:
            titleAttrs = [.font: theme.font(13), .foregroundColor: NSColor(hex: 0x262626), .shadow: Aqua.defaultEngraved]
        case .platinum:
            titleAttrs = [.font: theme.font(12), .foregroundColor: NSColor.black, .strokeWidth: -2.5]
        case .terminal:
            titleAttrs = [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor(hex: 0xC4C4C4)]
        default:
            titleAttrs = [.font: theme.font(12.5, bold: true), .foregroundColor: theme.palette.text]
        }

        if case .platinum = SettingsChrome.style(for: theme) {
            let ts = (windowTitle as NSString).size(withAttributes: titleAttrs)
            let plate = NSRect(x: b.midX - ts.width / 2 - 8, y: 2, width: ts.width + 16, height: titleH - 4)
            PlatinumRenderer.face.setFill()
            plate.fill()
        }
        theme.drawCentered(windowTitle, in: NSRect(x: 80, y: 0, width: b.width - 160, height: titleH), attributes: titleAttrs)

        // Traffic lights
        let hoveredAny = hoveredTrafficLight != nil
        for (i, r) in trafficLightRects.enumerated() {
            SettingsChrome.drawTrafficLight(in: r, kind: i, hovered: hoveredAny, theme: theme)
        }

        // Toolbar search well
        SettingsChrome.drawToolbarSearchWell(searchWellRect, theme: theme)

        // 2. Identity / Quick Status Band
        let identityRect = NSRect(x: 0, y: Self.toolbarHeight, width: b.width, height: Self.identityHeight)
        SettingsChrome.drawIdentityBand(identityRect, theme: theme)

        let idLabelPara = NSMutableParagraphStyle()
        idLabelPara.alignment = .right
        let idLabelAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(12),
            .foregroundColor: theme.palette.text,
            .paragraphStyle: idLabelPara,
        ]
        ("Atajo principal:" as NSString).draw(
            in: NSRect(x: 16, y: Self.toolbarHeight + 12, width: 136, height: 18),
            withAttributes: idLabelAttrs
        )

        let fieldR = identityFieldRect
        SettingsChrome.drawRecessedField(fieldR, theme: theme)
        let fieldPara = NSMutableParagraphStyle()
        fieldPara.lineBreakMode = .byTruncatingTail
        let fieldAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(12, bold: false),
            .foregroundColor: theme.palette.text,
            .paragraphStyle: fieldPara,
        ]
        let fh = (identityFieldText as NSString).size(withAttributes: fieldAttrs).height
        let textBox = NSRect(x: fieldR.minX + 8, y: (fieldR.midY - fh / 2).rounded(), width: fieldR.width - 16, height: fh + 2)
        (identityFieldText as NSString).draw(
            with: textBox,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: fieldAttrs
        )

        let subPara = NSMutableParagraphStyle()
        subPara.lineBreakMode = .byWordWrapping
        subPara.lineSpacing = 0.8
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(10.5),
            .foregroundColor: theme.palette.secondaryText,
            .paragraphStyle: subPara,
        ]
        (identitySubtitle as NSString).draw(
            with: NSRect(x: 160, y: Self.toolbarHeight + 35, width: b.width - 292, height: 34),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: subAttrs
        )

        // 3. Main Master-Detail Body Background
        let bodyY = Self.toolbarHeight + Self.identityHeight
        let bodyRect = NSRect(x: 0, y: bodyY, width: b.width, height: b.height - bodyY - Self.bottomBarHeight)
        theme.drawBody(bodyRect)

        // 4. Bottom Bar (Lock + Help)
        let bottomRect = NSRect(x: 0, y: b.height - Self.bottomBarHeight, width: b.width, height: Self.bottomBarHeight)
        SettingsChrome.drawBottomBar(bottomRect, theme: theme)

        let lockIconRect = NSRect(x: 16, y: bottomRect.midY - 12, width: 22, height: 24)
        SettingsChrome.drawPadlock(lockIconRect, locked: isLocked, theme: theme)

        let lockText = isLocked
            ? "Haz clic en el candado para realizar cambios."
            : "Haz clic en el candado para impedir más cambios."
        var lockAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(11.5),
            .foregroundColor: theme.palette.text.withAlphaComponent(0.9),
        ]
        if case .aqua = SettingsChrome.style(for: theme) {
            lockAttrs[.shadow] = Aqua.defaultEngraved
        }
        ThemeRenderer.drawBaselineCentered(lockText, atX: 46, midY: bottomRect.midY + 1, attributes: lockAttrs)
    }
}

/// Crisp in-window keyboard shortcuts cheat sheet toggled by the bottom-right `?` button.
private final class SettingsHelpOverlay: NSView {
    var theme: ThemeRenderer {
        didSet {
            closeButton.theme = theme
            needsDisplay = true
        }
    }
    var onDismiss: (() -> Void)?
    private let closeButton: ThemedButton

    private static let shortcuts: [(String, String)] = [
        ("↩", "Abrir resultado / copiar cálculo o portapapeles"),
        ("Tab", "Explorar carpeta · encadenar cálculo · autocompletar"),
        ("⌘↩", "Mostrar archivo o imagen en Finder / abrir enlace"),
        ("⌘C / ⇧⌘C", "Copiar ruta, texto o resultado"),
        ("⌘P", "Fijar o desfijar elemento en el portapapeles"),
        ("⌘⌫", "Quitar de «Lo que más usas» o eliminar clip"),
        ("⌘1", "Todas las apps (y volver a la búsqueda)"),
        ("⌘2 … ⌘9", "Abrir directamente el resultado N"),
        ("↑ ↓ · ⌃N ⌃P · ⌃J ⌃K", "Navegar por la lista de resultados"),
        ("⌘,", "Abrir esta ventana de Configuración desde el lanzador"),
        ("esc", "Limpiar búsqueda o cerrar la ventana"),
    ]

    override var isFlipped: Bool { true }

    init(frame: NSRect, theme: ThemeRenderer) {
        self.theme = theme
        self.closeButton = ThemedButton(
            frame: NSRect(x: frame.width - 96, y: frame.height - 34, width: 82, height: 22),
            theme: theme,
            title: "Cerrar",
            primary: true
        )
        super.init(frame: frame)
        closeButton.onClick = { [weak self] in self?.onDismiss?() }
        addSubview(closeButton)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        SettingsChrome.drawInsetBox(bounds, theme: theme)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.font(13, bold: true),
            .foregroundColor: theme.palette.text,
        ]
        ThemeRenderer.drawBaselineCentered("Atajos de teclado de MiyuCast", atX: 16, midY: 22, attributes: titleAttrs)
        SettingsChrome.drawEtchedDivider(y: 38, x: 14, width: bounds.width - 28, theme: theme)

        var y: CGFloat = 50
        for (i, pair) in Self.shortcuts.enumerated() {
            let rowR = NSRect(x: 14, y: y, width: bounds.width - 28, height: 24)
            if i % 2 == 1 {
                SettingsChrome.rowStripe(for: theme).setFill()
                rowR.fill()
            }
            let keyAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: SettingsChrome.accentFill(for: theme),
            ]
            let descAttrs: [NSAttributedString.Key: Any] = [
                .font: theme.font(11.5),
                .foregroundColor: theme.palette.text,
            ]
            ThemeRenderer.drawBaselineCentered(pair.0, atX: 22, midY: rowR.midY, attributes: keyAttrs)
            ThemeRenderer.drawBaselineCentered(pair.1, atX: 186, midY: rowR.midY, attributes: descAttrs)
            y += 24
        }
    }
}

private final class FlippedHostView: NSView {
    override var isFlipped: Bool { true }
}
