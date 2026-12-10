import AppKit
import MiyuCore

/// Callbacks and dependencies injected into the Settings window and its detail panes.
struct SettingsContext {
    let engine: SearchEngine
    let clipboard: ClipboardStore
    let agents: AgentMonitor
    let onOpenLauncher: () -> Void
    let onOpenClipboard: () -> Void
    let onOpenAgents: () -> Void
    let onPickHotKey: (Int) -> Void
    let onPickClipboardHotKey: (Int) -> Void
    let onReindex: () -> Void
    let onClearHistory: () -> Void
    let onClearClipboard: () -> Void
}

/// Builds the right-hand high-density inspector view for each `SettingsSection`.
enum SettingsDetailBuilder {
    static func build(section: SettingsSection,
                      size: NSSize,
                      theme: ThemeRenderer,
                      locked: Bool,
                      context: SettingsContext,
                      onMutate: @escaping () -> Void) -> NSView {
        let root = FlippedContainer(frame: NSRect(origin: .zero, size: size))
        let w = size.width
        let editable = !locked

        switch section {
        case .general:
            buildGeneral(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .appearance:
            buildAppearance(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .agents:
            buildAgents(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .clipboard:
            buildClipboard(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .files:
            buildFiles(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .calculator:
            buildCalculator(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .web:
            buildWeb(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .commands:
            buildCommands(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .settingsPanes:
            buildSettingsPanes(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .memory:
            buildMemory(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        case .apps:
            buildApps(in: root, width: w, theme: theme, editable: editable, context: context, onMutate: onMutate)
        }
        return root
    }

    // MARK: - Helpers

    private static let labelW: CGFloat = 114
    private static let controlX: CGFloat = 122
    private static var scrollMemory: [String: CGFloat] = [:]

    static func resetScrollMemory() { scrollMemory.removeAll() }

    /// Restores the list's previous scroll (so rebuilding the pane never moves it) and keeps it updated.
    private static func rememberScroll(_ list: ThemedInsetListView, key: String, centerSelection: Bool = false) {
        if let saved = scrollMemory[key] {
            list.scrollPosition = saved
        } else if centerSelection {
            list.centerOnSelected()
        }
        scrollMemory[key] = list.scrollPosition
        list.onScroll = { scrollMemory[key] = $0 }
    }

    private static func addHeader(to root: NSView, width: CGFloat, theme: ThemeRenderer,
                                  statusTitle: String, detail: String, active: Bool,
                                  actionTitle: String?, actionEnabled: Bool = true,
                                  onAction: (() -> Void)? = nil) -> CGFloat {
        let header = ThemedStatusHeader(
            frame: NSRect(x: 0, y: 0, width: width, height: 80),
            theme: theme,
            statusTitle: statusTitle,
            detailText: detail,
            isActive: active,
            actionTitle: actionTitle,
            onAction: onAction
        )
        header.actionEnabled = actionEnabled
        root.addSubview(header)
        root.addSubview(ThemedDivider(frame: NSRect(x: 0, y: 84, width: width, height: 2), theme: theme))
        return 96
    }

    private static func addRowLabel(_ text: String, y: CGFloat, to root: NSView, theme: ThemeRenderer) {
        let lbl = ThemedLabel(
            frame: NSRect(x: 0, y: y, width: labelW, height: 18),
            theme: theme,
            text: text,
            fontSize: 11.8,
            alignment: .right
        )
        root.addSubview(lbl)
    }

    // MARK: - 1. General & Hotkeys

    private static func buildGeneral(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                     editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "MiyuCast: Activo",
            detail: SettingsSection.general.description,
            active: true,
            actionTitle: "Abrir lanzador",
            onAction: context.onOpenLauncher
        )

        // Launcher Hotkey
        addRowLabel("Lanzador:", y: y, to: root, theme: theme)
        let currentHK = Preferences.hotKeyPreset
        for (i, preset) in HotKey.presets.enumerated() {
            let shortTitle = i == 2 ? "⌘ Espacio (desactiva Spotlight)" : preset.title
            let radio = ThemedRadioOption(
                frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
                theme: theme,
                title: shortTitle,
                selected: currentHK == i
            ) {
                context.onPickHotKey(i)
                onMutate()
            }
            radio.isEnabled = editable
            root.addSubview(radio)
            y += 20
        }

        y += 6
        addRowLabel("Portapapeles:", y: y, to: root, theme: theme)
        let cbPresets = HotKey.clipboardPresets
        let cbSeg = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y - 2, width: w - controlX, height: 22),
            theme: theme,
            segments: cbPresets.enumerated().map { idx, p in
                ThemedSegmentedBar.Segment(
                    title: idx == cbPresets.count - 1 ? "Off" : p.title,
                    isSelected: Preferences.clipboardHotKeyPreset == idx
                )
            }
        ) { idx in
            context.onPickClipboardHotKey(idx)
            onMutate()
        }
        cbSeg.isEnabled = editable
        root.addSubview(cbSeg)
        y += 30

        root.addSubview(ThemedDivider(frame: NSRect(x: 0, y: y, width: w, height: 2), theme: theme))
        y += 10

        addRowLabel("Arranque:", y: y, to: root, theme: theme)
        let loginCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Abrir MiyuCast al encender la computadora",
            checked: LoginItem.isEnabled
        ) { on in
            do {
                try LoginItem.setEnabled(on)
            } catch {
                NSApp.activate(ignoringOtherApps: true)
                let a = NSAlert()
                a.messageText = "No se pudo cambiar el inicio automático"
                a.informativeText = "Mueve MiyuCast.app a /Applications e inténtalo de nuevo.\n\n\(error.localizedDescription)"
                a.runModal()
            }
            onMutate()
        }
        loginCB.isEnabled = editable
        root.addSubview(loginCB)
        y += 21

        let loginStatus = ThemedLabel(
            frame: NSRect(x: controlX + 24, y: y, width: w - controlX - 24, height: 16),
            theme: theme,
            text: LoginItem.statusText,
            fontSize: 10.5,
            secondary: true
        )
        root.addSubview(loginStatus)
        y += 20

        if LoginItem.needsApproval {
            let approve = ThemedButton(
                frame: NSRect(x: controlX + 24, y: y, width: 190, height: 22),
                theme: theme,
                title: "Abrir Ítems de inicio…"
            ) {
                LoginItem.openSystemSettings()
            }
            root.addSubview(approve)
            y += 28
        }

        root.addSubview(ThemedDivider(frame: NSRect(x: 0, y: y, width: w, height: 2), theme: theme))
        y += 10

        addRowLabel("Opciones:", y: y, to: root, theme: theme)
        let previewCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Vista previa lateral (archivos y clips)",
            checked: Preferences.previewEnabled
        ) { val in
            Preferences.previewEnabled = val
            onMutate()
        }
        previewCB.isEnabled = editable
        root.addSubview(previewCB)
        y += 22

        let runningCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Mostrar indicador en aplicaciones abiertas",
            checked: Preferences.showRunningIndicator
        ) { val in
            Preferences.showRunningIndicator = val
            onMutate()
        }
        runningCB.isEnabled = editable
        root.addSubview(runningCB)
        y += 28

        let mem = String(format: "Consumo actual: %.1f MB · %d elementos en índice · %d clips",
                         Memory.footprintMB(), context.engine.items.count, context.clipboard.count)
        let stats = ThemedLabel(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 16),
            theme: theme,
            text: mem,
            fontSize: 10.5,
            secondary: true
        )
        root.addSubview(stats)
    }

    // MARK: - 2. Appearance & Themes

    private static func buildAppearance(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                        editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let saved = Appearance.savedSettings
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Tema actual: \(saved.theme.name)",
            detail: saved.theme.subtitle,
            active: true,
            actionTitle: "Abrir lanzador",
            onAction: context.onOpenLauncher
        )

        // High-density theme list (grouped)
        addRowLabel("Tema:", y: y + 2, to: root, theme: theme)
        let listH: CGFloat = 148
        let themeList = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: listH),
            theme: theme
        )
        themeList.rowHeight = 22
        themeList.usesStripes = true
        themeList.isEnabled = editable

        var rows: [ThemedInsetListView.Row] = []
        for group in ThemeID.Group.allCases {
            rows.append(ThemedInsetListView.Row(id: "grp:\(group.title)", title: group.title, isHeader: true))
            for id in ThemeID.allCases where id.group == group {
                rows.append(ThemedInsetListView.Row(
                    id: id.rawValue,
                    title: id.name,
                    swatchHexes: id.swatchHexes
                ))
            }
        }
        themeList.rows = rows
        themeList.selectedID = saved.theme.rawValue
        rememberScroll(themeList, key: "appearance.themes", centerSelection: true)
        themeList.onSelect = { raw in
            guard editable, let id = ThemeID(rawValue: raw) else { return }
            Appearance.update { $0.theme = id }
            onMutate()
        }
        root.addSubview(themeList)
        y += listH + 10

        // Accent color swatches (enabled for all 27 themes)
        addRowLabel("Acento:", y: y, to: root, theme: theme)
        let swatchBar = ThemedAccentSwatchBar(
            frame: NSRect(x: controlX, y: y - 1, width: w - controlX, height: 20),
            theme: theme,
            selected: saved.accent
        ) { choice in
            Appearance.update { $0.accent = choice }
            onMutate()
        }
        swatchBar.isEnabled = editable
        root.addSubview(swatchBar)
        y += 22

        let accentCaption = saved.accent == .system
            ? "Del sistema (color propio del tema)"
            : saved.accent.name
        let note = ThemedLabel(
            frame: NSRect(x: controlX, y: y - 2, width: w - controlX, height: 14),
            theme: theme,
            text: accentCaption,
            fontSize: 10,
            secondary: true
        )
        root.addSubview(note)
        y += 16

        // Density radios side-by-side
        addRowLabel("Densidad:", y: y, to: root, theme: theme)
        let comf = ThemedRadioOption(
            frame: NSRect(x: controlX, y: y, width: 126, height: 19),
            theme: theme,
            title: "Cómoda (46 pt)",
            selected: saved.density == .comfortable
        ) {
            Appearance.update { $0.density = .comfortable }
            onMutate()
        }
        comf.isEnabled = editable
        root.addSubview(comf)

        let comp = ThemedRadioOption(
            frame: NSRect(x: controlX + 132, y: y, width: 132, height: 19),
            theme: theme,
            title: "Compacta (34 pt)",
            selected: saved.density == .compact
        ) {
            Appearance.update { $0.density = .compact }
            onMutate()
        }
        comp.isEnabled = editable
        root.addSubview(comp)
        y += 25

        // Visible rows segmented bar
        addRowLabel("Filas visibles:", y: y + 1, to: root, theme: theme)
        let opts = Appearance.visibleRowOptions
        let rowSeg = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y - 1, width: 176, height: 22),
            theme: theme,
            segments: opts.map { ThemedSegmentedBar.Segment(title: "\($0)", isSelected: saved.visibleRows == $0) }
        ) { idx in
            Appearance.update { $0.visibleRows = opts[idx] }
            onMutate()
        }
        rowSeg.isEnabled = editable
        root.addSubview(rowSeg)
    }

    // MARK: - 3. Clipboard

    private static func buildClipboard(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                       editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.clipboardEnabled
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Portapapeles: \(on ? "Activado" : "Desactivado")",
            detail: SettingsSection.clipboard.description,
            active: on,
            actionTitle: "Abrir portapapeles",
            actionEnabled: on,
            onAction: context.onOpenClipboard
        )

        addRowLabel("Atajo rápido:", y: y, to: root, theme: theme)
        let cur = Preferences.clipboardHotKeyPreset
        for (i, preset) in HotKey.clipboardPresets.enumerated() {
            let radio = ThemedRadioOption(
                frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
                theme: theme,
                title: preset.title,
                selected: cur == i
            ) {
                context.onPickClipboardHotKey(i)
                onMutate()
            }
            radio.isEnabled = editable && on
            root.addSubview(radio)
            y += 20
        }

        y += 6
        addRowLabel("Contenido:", y: y, to: root, theme: theme)
        let imgCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Guardar imágenes copiadas (PNG en disco)",
            checked: Preferences.clipboardSaveImages
        ) { val in
            Preferences.clipboardSaveImages = val
            onMutate()
        }
        imgCB.isEnabled = editable && on
        root.addSubview(imgCB)
        y += 26

        addRowLabel("Límite:", y: y + 1, to: root, theme: theme)
        let limits = Preferences.clipboardLimitOptions
        let limitSeg = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y - 1, width: 204, height: 22),
            theme: theme,
            segments: limits.map { ThemedSegmentedBar.Segment(title: "\($0)", isSelected: Preferences.clipboardMaxEntries == $0) }
        ) { idx in
            Preferences.clipboardMaxEntries = limits[idx]
            context.clipboard.applyPreferences()
            onMutate()
        }
        limitSeg.isEnabled = editable && on
        root.addSubview(limitSeg)
        y += 32

        root.addSubview(ThemedDivider(frame: NSRect(x: 0, y: y, width: w, height: 2), theme: theme))
        y += 10

        let entries = context.clipboard.history.entries
        let imgCount = entries.filter(\.isImage).count
        let pinnedCount = entries.filter(\.pinned).count
        let totalBytes = entries.reduce(0) { $0 + $1.imageByteCount }
        let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(totalBytes), countStyle: .file)

        addRowLabel("Almacenado:", y: y, to: root, theme: theme)
        let info = ThemedLabel(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 18),
            theme: theme,
            text: "\(entries.count) elementos (\(imgCount) imágenes · \(pinnedCount) fijados · \(sizeStr))",
            fontSize: 11.2,
            secondary: true
        )
        root.addSubview(info)
        y += 24

        let clearBtn = ThemedButton(
            frame: NSRect(x: controlX, y: y, width: 142, height: 22),
            theme: theme,
            title: "Vaciar portapapeles…"
        ) {
            context.onClearClipboard()
            onMutate()
        }
        clearBtn.isEnabled = editable && !entries.isEmpty
        root.addSubview(clearBtn)

        let revealBtn = ThemedButton(
            frame: NSRect(x: controlX + 150, y: y, width: 116, height: 22),
            theme: theme,
            title: "Ver carpeta…"
        ) {
            NSWorkspace.shared.open(context.clipboard.storageDir)
        }
        root.addSubview(revealBtn)
    }

    // MARK: - 4. File Search & Paths

    private static func buildFiles(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                   editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.fileSearchEnabled
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Búsqueda de archivos: \(on ? "Activada" : "Desactivada")",
            detail: SettingsSection.files.description,
            active: on,
            actionTitle: "Restaurar",
            actionEnabled: editable && (!Preferences.excludedFolders.isEmpty || Preferences.fileSearchScopeAll || !Preferences.pathBrowserEnabled)
        ) {
            Preferences.fileSearchScopeAll = false
            Preferences.pathBrowserEnabled = true
            Preferences.excludedFolders = []
            onMutate()
        }

        addRowLabel("Alcance:", y: y, to: root, theme: theme)
        let homeRadio = ThemedRadioOption(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Carpeta de inicio (~)",
            selected: !Preferences.fileSearchScopeAll
        ) {
            Preferences.fileSearchScopeAll = false
            onMutate()
        }
        homeRadio.isEnabled = editable && on
        root.addSubview(homeRadio)
        y += 20

        let allRadio = ThemedRadioOption(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Todo el equipo",
            selected: Preferences.fileSearchScopeAll
        ) {
            Preferences.fileSearchScopeAll = true
            onMutate()
        }
        allRadio.isEnabled = editable && on
        root.addSubview(allRadio)
        y += 24

        addRowLabel("Navegación:", y: y, to: root, theme: theme)
        let pathCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Explorar rutas con ~/ o / (Tab)",
            checked: Preferences.pathBrowserEnabled
        ) { val in
            Preferences.pathBrowserEnabled = val
            onMutate()
        }
        pathCB.isEnabled = editable
        root.addSubview(pathCB)
        y += 26

        // Inset excluded folders box + [+][-] bar (classic Sharing list widget)
        addRowLabel("Excluidas:", y: y + 2, to: root, theme: theme)
        let listH: CGFloat = 112
        let excludedList = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: listH),
            theme: theme
        )
        excludedList.rowHeight = 22
        excludedList.isEnabled = editable

        let builtIn = ["/Library/ (sistema)", "/node_modules/ (dependencias)", "/.* (archivos ocultos)"]
        let custom = Preferences.excludedFolders
        var rows = builtIn.enumerated().map { idx, label in
            ThemedInsetListView.Row(id: "builtin:\(idx)", title: label, trailing: "Fija", symbol: "folder.badge.minus", dimmed: true)
        }
        rows += custom.map { path in
            ThemedInsetListView.Row(id: "custom:" + path, title: (path as NSString).abbreviatingWithTildeInPath, symbol: "folder")
        }
        excludedList.rows = rows
        excludedList.selectedID = custom.first.map { "custom:" + $0 }
        rememberScroll(excludedList, key: "files.excluded")
        root.addSubview(excludedList)

        let plusMinus = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y + listH - 1, width: 48, height: 21),
            theme: theme,
            segments: [
                ThemedSegmentedBar.Segment(symbol: "plus", isEnabled: editable),
                ThemedSegmentedBar.Segment(symbol: "minus", isEnabled: editable && !custom.isEmpty),
            ]
        ) { idx in
            if idx == 0 {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.allowsMultipleSelection = false
                panel.prompt = "Excluir"
                if panel.runModal() == .OK, let url = panel.url {
                    var list = Preferences.excludedFolders
                    if !list.contains(url.path) {
                        list.append(url.path)
                        Preferences.excludedFolders = list
                        onMutate()
                    }
                }
            } else if let sel = excludedList.selectedID, sel.hasPrefix("custom:") {
                let path = String(sel.dropFirst("custom:".count))
                Preferences.excludedFolders = Preferences.excludedFolders.filter { $0 != path }
                onMutate()
            }
        }
        plusMinus.isEnabled = editable
        root.addSubview(plusMinus)

        let hint = ThemedLabel(
            frame: NSRect(x: controlX + 56, y: y + listH + 2, width: w - controlX - 56, height: 16),
            theme: theme,
            text: "Carpetas ignoradas por Spotlight.",
            fontSize: 10.2,
            secondary: true
        )
        root.addSubview(hint)
    }

    // MARK: - 5. Calculator & Units

    private static func buildCalculator(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                        editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.calculatorEnabled || Preferences.unitConverterEnabled
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Calculadora y unidades: \(on ? "Activada" : "Desactivada")",
            detail: SettingsSection.calculator.description,
            active: on,
            actionTitle: "Probar en lanzador",
            onAction: context.onOpenLauncher
        )

        addRowLabel("Funciones:", y: y, to: root, theme: theme)
        let calcCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Evaluar expresiones matemáticas (+, -, *, /, ^, !, sqrt)",
            checked: Preferences.calculatorEnabled
        ) { val in
            Preferences.calculatorEnabled = val
            onMutate()
        }
        calcCB.isEnabled = editable
        root.addSubview(calcCB)
        y += 22

        let unitCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Convertir unidades (longitud, peso, temperatura, datos)",
            checked: Preferences.unitConverterEnabled
        ) { val in
            Preferences.unitConverterEnabled = val
            onMutate()
        }
        unitCB.isEnabled = editable
        root.addSubview(unitCB)
        y += 30

        addRowLabel("Ejemplos:", y: y + 2, to: root, theme: theme)
        let examples = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 156),
            theme: theme,
            headerLeft: nil,
            headerRight: "Expresión y resultado"
        )
        examples.rowHeight = 22
        examples.usesStripes = true
        examples.rows = [
            .init(id: "e1", title: "12*(3+4)/2", trailing: "= 42"),
            .init(id: "e2", title: "2^10 + sqrt(144)", trailing: "= 1036"),
            .init(id: "e3", title: "5!", trailing: "= 120"),
            .init(id: "e4", title: "100 km a mi", trailing: "= 62.14 mi"),
            .init(id: "e5", title: "72 f a c", trailing: "= 22.22 °C"),
            .init(id: "e6", title: "16 gb a mb", trailing: "= 16384 MB"),
        ]
        root.addSubview(examples)

        let tip = ThemedLabel(
            frame: NSRect(x: controlX, y: y + 162, width: w - controlX, height: 16),
            theme: theme,
            text: "↩ copia el resultado al portapapeles · Tab encadena el cálculo.",
            fontSize: 10.5,
            secondary: true
        )
        root.addSubview(tip)
    }

    // MARK: - 6. Web & Links

    private static func buildWeb(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                 editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.webFeaturesEnabled
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Atajos web y enlaces: \(on ? "Activados" : "Desactivados")",
            detail: SettingsSection.web.description,
            active: on,
            actionTitle: "Restaurar",
            actionEnabled: editable && (Preferences.defaultSearchEngine != .google || !Preferences.directLinksEnabled)
        ) {
            Preferences.defaultSearchEngine = .google
            Preferences.directLinksEnabled = true
            onMutate()
        }

        addRowLabel("Buscador:", y: y + 1, to: root, theme: theme)
        let engines = WebSearchEngine.allCases
        let engSeg = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y - 1, width: w - controlX, height: 22),
            theme: theme,
            segments: engines.map {
                ThemedSegmentedBar.Segment(title: $0.name, isSelected: Preferences.defaultSearchEngine == $0)
            }
        ) { idx in
            Preferences.defaultSearchEngine = engines[idx]
            onMutate()
        }
        engSeg.isEnabled = editable && on
        root.addSubview(engSeg)
        y += 28

        addRowLabel("Enlaces:", y: y, to: root, theme: theme)
        let linkCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Detectar URLs directas (github.com, https://…)",
            checked: Preferences.directLinksEnabled
        ) { val in
            Preferences.directLinksEnabled = val
            onMutate()
        }
        linkCB.isEnabled = editable && on
        root.addSubview(linkCB)
        y += 26

        addRowLabel("Prefijos:", y: y + 2, to: root, theme: theme)
        let listH: CGFloat = 136
        let bangList = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: listH),
            theme: theme,
            headerLeft: nil,
            headerRight: "Prefijo · Servicio"
        )
        bangList.rowHeight = 22
        bangList.usesStripes = true
        bangList.isEnabled = editable

        var rows = QuickResults.builtInBangsInfo.map { b in
            ThemedInsetListView.Row(
                id: "built:\(b.prefixes.first ?? "")",
                title: "\(b.prefixes.joined(separator: ", ")) — \(b.name)",
                trailing: b.example,
                symbol: "globe"
            )
        }
        let customs = Preferences.customWebBangs
        rows += customs.enumerated().map { idx, c in
            ThemedInsetListView.Row(
                id: "custom:\(idx)",
                title: "\(c.prefix) — \(c.name)",
                trailing: "Personalizado",
                symbol: "star.fill"
            )
        }
        bangList.rows = rows
        bangList.selectedID = customs.isEmpty ? rows.first?.id : "custom:0"
        rememberScroll(bangList, key: "web.bangs")
        root.addSubview(bangList)

        let plusMinus = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y + listH - 1, width: 48, height: 21),
            theme: theme,
            segments: [
                ThemedSegmentedBar.Segment(symbol: "plus", isEnabled: editable && on),
                ThemedSegmentedBar.Segment(symbol: "minus", isEnabled: editable && on && !customs.isEmpty),
            ]
        ) { idx in
            if idx == 0 {
                promptNewWebBang(onAdd: { bang in
                    var list = Preferences.customWebBangs
                    list.removeAll { $0.prefix.lowercased() == bang.prefix.lowercased() }
                    list.append(bang)
                    Preferences.customWebBangs = list
                    onMutate()
                })
            } else if let sel = bangList.selectedID, sel.hasPrefix("custom:"),
                      let i = Int(sel.dropFirst("custom:".count)),
                      i >= 0, i < Preferences.customWebBangs.count {
                var list = Preferences.customWebBangs
                list.remove(at: i)
                Preferences.customWebBangs = list
                onMutate()
            }
        }
        plusMinus.isEnabled = editable && on
        root.addSubview(plusMinus)

        let note = ThemedLabel(
            frame: NSRect(x: controlX + 56, y: y + listH + 2, width: w - controlX - 56, height: 16),
            theme: theme,
            text: "URL con %@ para la consulta.",
            fontSize: 10.2,
            secondary: true
        )
        root.addSubview(note)
    }

    private static func promptNewWebBang(onAdd: (CustomWebBang) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Nuevo atajo web"
        alert.informativeText = "Escribe un prefijo corto (ej. mdn), nombre y URL con %@ para la consulta."
        alert.addButton(withTitle: "Añadir")
        alert.addButton(withTitle: "Cancelar")

        let stack = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 84))
        let prefixField = NSTextField(frame: NSRect(x: 0, y: 58, width: 96, height: 22))
        prefixField.placeholderString = "Prefijo (mdn)"
        let nameField = NSTextField(frame: NSRect(x: 104, y: 58, width: 216, height: 22))
        nameField.placeholderString = "Nombre (MDN Web Docs)"
        let urlField = NSTextField(frame: NSRect(x: 0, y: 26, width: 320, height: 22))
        urlField.placeholderString = "https://developer.mozilla.org/search?q=%@"
        stack.addSubview(prefixField)
        stack.addSubview(nameField)
        stack.addSubview(urlField)
        alert.accessoryView = stack

        if alert.runModal() == .alertFirstButtonReturn {
            let p = prefixField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let n = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let u = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !p.isEmpty, !u.isEmpty else { return }
            onAdd(CustomWebBang(prefix: p, name: n.isEmpty ? p.uppercased() : n, urlTemplate: u))
        }
    }

    // MARK: - 7. System Commands

    private static func buildCommands(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                      editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.systemCommandsEnabled
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Comandos del sistema: \(on ? "Activados" : "Desactivados")",
            detail: SettingsSection.commands.description,
            active: on,
            actionTitle: "Abrir lanzador",
            onAction: context.onOpenLauncher
        )

        addRowLabel("Seguridad:", y: y, to: root, theme: theme)
        let destCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Incluir críticos (Reiniciar, Apagar, Papelera)",
            checked: Preferences.destructiveCommandsEnabled
        ) { val in
            Preferences.destructiveCommandsEnabled = val
            context.engine.reloadCommands()
            onMutate()
        }
        destCB.isEnabled = editable && on
        root.addSubview(destCB)
        y += 28

        addRowLabel("Incluidos:", y: y + 2, to: root, theme: theme)
        let list = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 196),
            theme: theme,
            headerLeft: nil,
            headerRight: "Comando · Categoría"
        )
        list.rowHeight = 22
        list.usesStripes = true
        list.rows = SystemCommands.systemSummaries.map { c in
            let active = on && (!c.isDestructive || Preferences.destructiveCommandsEnabled)
            return ThemedInsetListView.Row(
                id: c.id,
                title: c.title,
                trailing: c.isDestructive ? "Crítico" : "Sistema",
                symbol: c.isDestructive ? "exclamationmark.triangle" : "bolt.fill",
                dimmed: !active
            )
        }
        rememberScroll(list, key: "commands.list")
        root.addSubview(list)
    }

    // MARK: - 8. System Settings Panes

    private static func buildSettingsPanes(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                           editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.settingsPanesEnabled
        let panes = SettingsPanes.all
        let y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Ajustes del Sistema: \(on ? "Activados" : "Desactivados")",
            detail: SettingsSection.settingsPanes.description,
            active: on,
            actionTitle: "Abrir Ajustes…"
        ) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.systempreferences.GeneralSettings") {
                NSWorkspace.shared.open(url)
            }
        }

        addRowLabel("Paneles (\(panes.count)):", y: y + 2, to: root, theme: theme)
        let list = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 226),
            theme: theme,
            headerLeft: nil,
            headerRight: "Panel de macOS · Alias"
        )
        list.rowHeight = 22
        list.usesStripes = true
        list.rows = panes.map { item in
            let alias = item.searchTexts.dropFirst().prefix(2).joined(separator: ", ")
            return ThemedInsetListView.Row(
                id: item.id,
                title: item.title,
                trailing: alias,
                symbol: "gearshape",
                dimmed: !on
            )
        }
        list.onDoubleClick = { id in
            if let item = panes.first(where: { $0.id == id }) {
                ItemActions.perform(item, reveal: false)
            }
        }
        rememberScroll(list, key: "panes.list")
        root.addSubview(list)
    }

    // MARK: - 9. Memory & Learning

    private static func buildMemory(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                    editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.learningEnabled
        let recents = context.engine.recents(40)
        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Memoria y aprendizaje: \(on ? "Activado" : "Desactivado")",
            detail: SettingsSection.memory.description,
            active: on,
            actionTitle: "Borrar historial…",
            actionEnabled: editable && (!recents.isEmpty || !context.engine.frecency.recordedIDs.isEmpty)
        ) {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "¿Borrar todo el historial?"
            a.informativeText = "MiyuCast olvidará lo que más usas, los archivos y búsquedas recordados y los prefijos aprendidos."
            a.addButton(withTitle: "Borrar")
            a.addButton(withTitle: "Cancelar")
            a.buttons.first?.hasDestructiveAction = true
            if a.runModal() == .alertFirstButtonReturn {
                context.onClearHistory()
                onMutate()
            }
        }

        addRowLabel("Opciones:", y: y, to: root, theme: theme)
        let recentsCB = ThemedCheckbox(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: 19),
            theme: theme,
            title: "Mostrar «Lo que más usas» con el buscador vacío",
            checked: Preferences.showRecentsWhenEmpty
        ) { val in
            Preferences.showRecentsWhenEmpty = val
            onMutate()
        }
        recentsCB.isEnabled = editable && on
        root.addSubview(recentsCB)
        y += 28

        addRowLabel("Más usados (\(recents.count)):", y: y + 2, to: root, theme: theme)
        let listH: CGFloat = 158
        let memList = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: listH),
            theme: theme,
            headerLeft: nil,
            headerRight: "Elemento recordado"
        )
        memList.rowHeight = 22
        memList.usesStripes = true
        memList.isEnabled = editable
        if recents.isEmpty {
            memList.rows = [.init(id: "empty", title: "Aún no hay elementos frecuentes registrados.", dimmed: true)]
        } else {
            memList.rows = recents.map { item in
                ThemedInsetListView.Row(id: item.id, title: item.title, trailing: item.kind.label, symbol: "clock")
            }
            memList.selectedID = recents.first?.id
        }
        rememberScroll(memList, key: "memory.recents")
        root.addSubview(memList)

        let removeBar = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y + listH - 1, width: 28, height: 21),
            theme: theme,
            segments: [ThemedSegmentedBar.Segment(symbol: "minus", isEnabled: editable && !recents.isEmpty)]
        ) { _ in
            guard let id = memList.selectedID, id != "empty" else { return }
            context.engine.forget(id: id)
            onMutate()
        }
        removeBar.isEnabled = editable && !recents.isEmpty
        root.addSubview(removeBar)

        let hint = ThemedLabel(
            frame: NSRect(x: controlX + 36, y: y + listH + 2, width: w - controlX - 36, height: 16),
            theme: theme,
            text: "Selecciona un elemento y pulsa «−» para olvidarlo.",
            fontSize: 10.2,
            secondary: true
        )
        root.addSubview(hint)
    }

    // MARK: - 10. App Folders

    private static func buildApps(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                  editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let appCount = context.engine.appCount
        let y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: "Catálogo de apps: \(appCount) aplicaciones",
            detail: SettingsSection.apps.description,
            active: true,
            actionTitle: "Reindexar apps"
        ) {
            context.onReindex()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onMutate() }
        }

        addRowLabel("Carpetas:", y: y + 2, to: root, theme: theme)
        let listH: CGFloat = 176
        let folderList = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: listH),
            theme: theme,
            headerLeft: nil,
            headerRight: "Ruta de búsqueda"
        )
        folderList.rowHeight = 22
        folderList.usesStripes = true
        folderList.isEnabled = editable

        let defaults = AppScanner.defaultRoots
        let custom = Preferences.customAppFolders
        var rows = defaults.enumerated().map { idx, path in
            ThemedInsetListView.Row(
                id: "def:\(idx)",
                title: (path as NSString).abbreviatingWithTildeInPath,
                trailing: "Sistema",
                symbol: "folder.fill",
                dimmed: false
            )
        }
        rows += custom.map { path in
            ThemedInsetListView.Row(
                id: "usr:" + path,
                title: (path as NSString).abbreviatingWithTildeInPath,
                trailing: "Personalizada",
                symbol: "folder.badge.plus"
            )
        }
        folderList.rows = rows
        folderList.selectedID = custom.first.map { "usr:" + $0 } ?? rows.first?.id
        rememberScroll(folderList, key: "apps.folders")
        root.addSubview(folderList)

        let plusMinus = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y + listH - 1, width: 48, height: 21),
            theme: theme,
            segments: [
                ThemedSegmentedBar.Segment(symbol: "plus", isEnabled: editable),
                ThemedSegmentedBar.Segment(symbol: "minus", isEnabled: editable && !custom.isEmpty),
            ]
        ) { idx in
            if idx == 0 {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.allowsMultipleSelection = false
                panel.prompt = "Añadir carpeta"
                if panel.runModal() == .OK, let url = panel.url {
                    var list = Preferences.customAppFolders
                    if !list.contains(url.path) {
                        list.append(url.path)
                        Preferences.customAppFolders = list
                        context.onReindex()
                        onMutate()
                    }
                }
            } else if let sel = folderList.selectedID, sel.hasPrefix("usr:") {
                let path = String(sel.dropFirst("usr:".count))
                Preferences.customAppFolders = Preferences.customAppFolders.filter { $0 != path }
                context.onReindex()
                onMutate()
            }
        }
        plusMinus.isEnabled = editable
        root.addSubview(plusMinus)

        let hint = ThemedLabel(
            frame: NSRect(x: controlX + 56, y: y + listH + 2, width: w - controlX - 56, height: 16),
            theme: theme,
            text: "Incluye Finder y nombres en español.",
            fontSize: 10.2,
            secondary: true
        )
        root.addSubview(hint)
    }

    // MARK: - 11. Agents (T3 Code)

    private static func buildAgents(in root: NSView, width w: CGFloat, theme: ThemeRenderer,
                                    editable: Bool, context: SettingsContext, onMutate: @escaping () -> Void) {
        let on = Preferences.t3CodeAgentsEnabled
        let threads = context.agents.threads
        let relevant = context.agents.recentsThreads(limit: threads.count)
        let summary = AgentThread.recentsStatusSummary(for: relevant)
        let statusTitle: String
        if !on {
            statusTitle = "Agentes de T3 Code: Desactivado"
        } else if let summary {
            statusTitle = "T3 Code: \(summary)"
        } else {
            statusTitle = "Agentes de T3 Code: Activo"
        }

        var y = addHeader(
            to: root, width: w, theme: theme,
            statusTitle: statusTitle,
            detail: SettingsSection.agents.description,
            active: on,
            actionTitle: "Ver agentes",
            actionEnabled: on,
            onAction: context.onOpenAgents
        )

        addRowLabel("En Recientes:", y: y, to: root, theme: theme)
        let maxOptions = Preferences.t3CodeAgentRecentsOptions
        let maxSeg = ThemedSegmentedBar(
            frame: NSRect(x: controlX, y: y - 2, width: 160, height: 22),
            theme: theme,
            segments: maxOptions.map { n in
                ThemedSegmentedBar.Segment(title: "Hasta \(n)", isSelected: Preferences.t3CodeAgentsMaxInRecents == n)
            }
        ) { idx in
            Preferences.t3CodeAgentsMaxInRecents = maxOptions[idx]
            onMutate()
        }
        maxSeg.isEnabled = editable && on
        root.addSubview(maxSeg)
        y += 30

        let visibleThreads = Array(threads.sorted(by: AgentThread.sortsBefore).prefix(20))
        addRowLabel("Hilos (\(threads.count)):", y: y + 2, to: root, theme: theme)
        let listH: CGFloat = 160
        let list = ThemedInsetListView(
            frame: NSRect(x: controlX, y: y, width: w - controlX, height: listH),
            theme: theme,
            headerLeft: nil,
            headerRight: "Estado en T3 Code"
        )
        list.rowHeight = 22
        list.usesStripes = true
        list.isEnabled = on
        if !on {
            list.rows = [.init(id: "off", title: "Activa el módulo para ver el estado de T3 Code.", dimmed: true)]
        } else if visibleThreads.isEmpty {
            list.rows = [.init(id: "empty", title: "No se encontraron hilos recientes en ~/.t3/userdata/statev2.sqlite.", dimmed: true)]
        } else {
            list.rows = visibleThreads.map { t in
                let label = t.projectTitle.map { "\($0) · \(t.title)" } ?? t.title
                let sym: String
                switch t.status {
                case .needsAttention: sym = "exclamationmark.bubble"
                case .working: sym = "ellipsis.circle"
                case .failed: sym = "exclamationmark.triangle"
                case .completedUnread: sym = "checkmark.seal"
                case .completed: sym = "checkmark.circle"
                }
                return ThemedInsetListView.Row(id: t.id, title: label, trailing: t.status.badgeLabel, symbol: sym)
            }
            list.selectedID = visibleThreads.first?.id
            list.onDoubleClick = { id in
                if let thread = visibleThreads.first(where: { $0.id == id }) {
                    T3CodeAgentReader.openInT3Code(thread)
                }
            }
        }
        rememberScroll(list, key: "agents.list")
        root.addSubview(list)

        let hint = ThemedLabel(
            frame: NSRect(x: controlX, y: y + listH + 4, width: w - controlX, height: 16),
            theme: theme,
            text: "Solo lectura en statev2.sqlite · escribe «agentes» en el lanzador.",
            fontSize: 10.2,
            secondary: true
        )
        root.addSubview(hint)
    }
}

private final class FlippedContainer: NSView {
    override var isFlipped: Bool { true }
}
