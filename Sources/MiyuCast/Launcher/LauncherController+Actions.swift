import AppKit
import MiyuCore

/// Acting on results: open, reveal, copy, forget, and the right-click menu.
extension LauncherController {
    func open(_ index: Int, reveal: Bool) {
        guard index >= 0, index < list.rows.count else { return }
        open(list.rows[index].item, reveal: reveal)
    }

    func open(_ item: Item, reveal: Bool) {
        if !isClipboardMode && !isAgentsMode && item.id == SystemCommands.clipboardCommandID {
            engine.record(item, query: query.normalized)
            showClipboard(returnToSearch: true)
            return
        }
        if !isClipboardMode && !isAgentsMode && item.id == SystemCommands.agentsCommandID {
            engine.record(item, query: query.normalized)
            showAgents(returnToSearch: true)
            return
        }
        // "!ima" → "!imagen ": a bang suggestion fills the field instead of opening anything.
        if mode == .search, item.id.hasPrefix(QuickResults.bangHintPrefix), case .copy(let text) = item.action {
            setQuery(text)
            return
        }
        if mode == .search && item.id == SystemCommands.appsCommandID {
            engine.record(item, query: query.normalized)
            showApps(returnToSearch: true)
            return
        }
        if item.kind == .agent {
            if reveal, let path = item.path {
                hide()
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                return
            }
            hide()
            ItemActions.perform(item, reveal: false)
            return
        }
        if isClipboardMode, let entry = clipboard.entry(forItemID: item.id) {
            if reveal {
                if entry.isImage, let path = clipboard.imagePath(for: entry) {
                    hide()
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    return
                }
                if let text = entry.textValue, ClipboardEntry.looksLikeURL(text),
                   let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    hide()
                    NSWorkspace.shared.open(url)
                    return
                }
            }
            clipboard.copyToPasteboard(entry)
            hide()
            return
        }
        // A picture or article found on the web is not remembered (the search that found it is).
        if !item.id.hasPrefix(WebLookup.idPrefix) { engine.record(item, query: query.normalized) }
        hide()
        ItemActions.perform(item, reveal: reveal)
    }

    /// Removes the result from "most used" and forgets what was learned about it. It stays
    /// searchable (apps, commands); remembered files and searches leave the instant results.
    func forget(_ index: Int) {
        guard index >= 0, index < list.rows.count else { return }
        forget(list.rows[index].item, preferredIndex: index)
    }

    /// Tab completion: dives into folders, chains calculation/conversion values, or fills the title.
    func completeSelection() {
        guard let item = selectedItem else { return }
        if item.kind == .folder, let completed = PathBrowser.completionText(for: item) {
            setQuery(completed)
            return
        }
        if search.isPathMode, let completed = PathBrowser.completionText(for: item) {
            setQuery(completed)
            return
        }
        if case .copy(let value) = item.action {
            setQuery(value)
            return
        }
        setQuery(item.title)
    }

    func forget(_ item: Item, preferredIndex: Int) {
        guard engine.hasHistory(item) else { showStatusToast("No está en lo más usado"); return }
        engine.forget(item)
        queryChanged()
        list.selected = min(preferredIndex, max(0, list.rows.count - 1))
        showStatusToast("Quitado ✓")
    }

    func copySelection() {
        guard let item = selectedItem else { return }
        copy(item)
    }

    func copy(_ item: Item) {
        if isClipboardMode, let entry = clipboard.entry(forItemID: item.id) {
            clipboard.copyToPasteboard(entry)
            showStatusToast(entry.isImage ? "Imagen copiada ✓" : "Copiado ✓")
            return
        }
        let text = ItemActions.copyText(for: item)
        ItemActions.copy(text)
        showStatusToast(item.kind == .calc ? "Copiado: \(text) ✓" : "Copiado ✓")
    }

    func deleteClipboardSelection() {
        let index = list.selected
        guard isClipboardMode, let item = selectedItem, let entry = clipboard.entry(forItemID: item.id) else { return }
        deleteClipboardEntry(id: entry.id, preferredIndex: index)
    }

    func deleteClipboardEntry(id: String, preferredIndex: Int) {
        clipboard.remove(id: id)
        updateClipboardResults(keepSelection: false)
        list.selected = min(preferredIndex, max(0, list.rows.count - 1))
        showStatusToast("Eliminado ✓")
    }

    func togglePinClipboardSelection() {
        guard isClipboardMode, let item = selectedItem, let entry = clipboard.entry(forItemID: item.id) else { return }
        togglePinClipboardEntry(id: entry.id)
    }

    func togglePinClipboardEntry(id: String) {
        guard let pinned = clipboard.togglePin(id: id) else { return }
        showStatusToast(pinned ? "Fijado ✓" : "Desfijado ✓")
    }

    func clearClipboardWithConfirmation() {
        hide()
        Self.confirmClearClipboard(clipboard)
    }

    static func confirmClearClipboard(_ clipboard: ClipboardStore) {
        NSApp.activate(ignoringOtherApps: true)
        let hasPinned = clipboard.history.entries.contains(where: \.pinned)
        let a = NSAlert()
        a.messageText = "¿Vaciar el historial del portapapeles?"
        a.informativeText = "Se eliminarán el texto y las imágenes guardadas en el historial de MiyuCast."
        a.addButton(withTitle: "Vaciar todo")
        if hasPinned { a.addButton(withTitle: "Solo no fijados") }
        a.addButton(withTitle: "Cancelar")
        a.buttons.first?.hasDestructiveAction = true
        let response = a.runModal()
        if response == .alertFirstButtonReturn {
            clipboard.clear(keepPinned: false)
        } else if hasPinned && response == .alertSecondButtonReturn {
            clipboard.clear(keepPinned: true)
        }
    }

    private func runningApplication(for item: Item) -> NSRunningApplication? {
        guard item.kind == .app, let path = item.path else { return nil }
        let target = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        return NSWorkspace.shared.runningApplications.first { app in
            guard app.activationPolicy == .regular, !app.isTerminated, let url = app.bundleURL else { return false }
            return url.path == path || url.resolvingSymlinksInPath().path == target
        }
    }

    private func quitRunningApp(_ item: Item) {
        guard let app = runningApplication(for: item) else { return }
        app.terminate()
        if let path = item.path {
            for p in [path, URL(fileURLWithPath: path).resolvingSymlinksInPath().path] {
                list.runningPaths.remove(p)
                grid.runningPaths.remove(p)
            }
        }
        showStatusToast("Cerrando \(item.title)…")
    }

    func markAgentRead(_ item: Item) {
        guard agents.markRead(ids: [item.id]) > 0 else { return }
        showStatusToast("Marcado como leído ✓")
    }

    func markAllAgentsRead() {
        let n = agents.markAllRecentsRead()
        showStatusToast(n == 0 ? "No hay agentes por revisar" : n == 1 ? "1 agente marcado como leído ✓" : "\(n) agentes marcados como leídos ✓")
    }

    func refreshAgentsNow() {
        agents.refresh(urgent: true)
        showStatusToast("Actualizando agentes…")
    }

    func contextMenu(for index: Int) -> NSMenu {
        contextMenu(for: list.rows[index].item, index: index)
    }

    func contextMenu(for item: Item, index: Int) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        if item.kind == .agent {
            menu.addItem(ClosureMenuItem("Abrir en T3 Code") { [weak self] in
                self?.open(item, reveal: false)
            })
            if item.path != nil {
                menu.addItem(ClosureMenuItem("Mostrar proyecto en Finder") { [weak self] in
                    self?.open(item, reveal: true)
                })
            }
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Marcar como leído") { [weak self] in
                self?.markAgentRead(item)
            })
            menu.addItem(ClosureMenuItem("Marcar todos como leídos") { [weak self] in
                self?.markAllAgentsRead()
            })
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Copiar título") { [weak self] in
                ItemActions.copy(item.title)
                self?.showStatusToast("Copiado ✓")
            })
            if let path = item.path {
                menu.addItem(ClosureMenuItem("Copiar ruta del proyecto") { [weak self] in
                    ItemActions.copy(path)
                    self?.showStatusToast("Ruta copiada ✓")
                })
            }
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Actualizar estado") { [weak self] in
                self?.refreshAgentsNow()
            })
            if !isAgentsMode {
                menu.addItem(ClosureMenuItem("Ver todos los agentes de T3 Code") { [weak self] in
                    self?.showAgents(returnToSearch: true)
                })
            }
            return menu
        }
        if isClipboardMode, let entry = clipboard.entry(forItemID: item.id) {
            menu.addItem(ClosureMenuItem(entry.isImage ? "Copiar imagen" : "Copiar texto") { [weak self] in
                self?.open(item, reveal: false)
            })
            if entry.isImage, let path = clipboard.imagePath(for: entry) {
                menu.addItem(ClosureMenuItem("Guardar imagen como…") { [weak self] in
                    self?.hide()
                    self?.clipboard.saveImageAs(entry)
                })
                menu.addItem(ClosureMenuItem("Abrir imagen") { [weak self] in
                    self?.hide()
                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                })
                menu.addItem(ClosureMenuItem("Mostrar en Finder") { [weak self] in
                    self?.open(item, reveal: true)
                })
            } else if let text = entry.textValue, ClipboardEntry.looksLikeURL(text) {
                menu.addItem(ClosureMenuItem("Abrir enlace") { [weak self] in
                    self?.open(item, reveal: true)
                })
            }
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem(entry.pinned ? "Desfijar" : "Fijar") { [weak self] in
                self?.togglePinClipboardEntry(id: entry.id)
            })
            menu.addItem(ClosureMenuItem("Eliminar del portapapeles") { [weak self] in
                self?.deleteClipboardEntry(id: entry.id, preferredIndex: index)
            })
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Vaciar portapapeles…") { [weak self] in
                self?.clearClipboardWithConfirmation()
            })
            return menu
        }
        menu.addItem(ClosureMenuItem("Abrir") { [weak self] in self?.open(item, reveal: false) })
        if item.kind == .folder {
            menu.addItem(ClosureMenuItem("Explorar aquí") { [weak self] in
                if let path = PathBrowser.completionText(for: item) { self?.setQuery(path) }
            })
        }
        if item.path != nil {
            menu.addItem(ClosureMenuItem("Mostrar en Finder") { [weak self] in self?.open(item, reveal: true) })
        }
        menu.addItem(ClosureMenuItem(item.path != nil ? "Copiar ruta" : "Copiar") { [weak self] in
            self?.copy(item)
        })
        if runningApplication(for: item) != nil {
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem("Salir de \(item.title)") { [weak self] in
                self?.quitRunningApp(item)
            })
        }
        if isAppsMode { return menu }   // "most used" belongs to the search list
        menu.addItem(.separator())
        let forgetItem = ClosureMenuItem("Quitar de lo más usado") { [weak self] in
            self?.forget(item, preferredIndex: index)
        }
        forgetItem.isEnabled = engine.hasHistory(item)
        menu.addItem(forgetItem)
        return menu
    }
}
