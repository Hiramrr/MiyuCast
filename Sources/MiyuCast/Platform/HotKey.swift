import Carbon

/// System-wide hotkey through Carbon's RegisterEventHotKey: needs no Accessibility
/// permission and costs nothing while idle (no event tap).
final class HotKey {
    struct Preset {
        let title: String
        let shortTitle: String
        let modifiers: UInt32
        let keyCode: UInt32

        init(title: String, shortTitle: String? = nil, modifiers: UInt32, keyCode: UInt32 = UInt32(kVK_Space)) {
            self.title = title
            self.shortTitle = shortTitle ?? title
            self.modifiers = modifiers
            self.keyCode = keyCode
        }

        var isDisabled: Bool { modifiers == 0 && keyCode == 0 }
    }

    static let presets: [Preset] = [
        Preset(title: "⌥ Espacio", modifiers: UInt32(optionKey)),
        Preset(title: "⌃ Espacio", modifiers: UInt32(controlKey)),
        Preset(title: "⌘ Espacio (desactiva antes el de Spotlight)", shortTitle: "⌘ Espacio", modifiers: UInt32(cmdKey)),
        Preset(title: "⌥⌘ Espacio", modifiers: UInt32(optionKey | cmdKey)),
    ]

    static let clipboardPresets: [Preset] = [
        Preset(title: "⇧⌘V", modifiers: UInt32(shiftKey | cmdKey), keyCode: UInt32(kVK_ANSI_V)),
        Preset(title: "⌥⌘V", modifiers: UInt32(optionKey | cmdKey), keyCode: UInt32(kVK_ANSI_V)),
        Preset(title: "⌃⇧V", modifiers: UInt32(controlKey | shiftKey), keyCode: UInt32(kVK_ANSI_V)),
        Preset(title: "Desactivado", modifiers: 0, keyCode: 0),
    ]

    private static var handlers: [UInt32: () -> Void] = [:]
    private static var handlerInstalled = false

    let id: UInt32
    var onPress: (() -> Void)? {
        didSet { Self.handlers[id] = onPress }
    }
    private var ref: EventHotKeyRef?

    init(id: UInt32 = 1) {
        self.id = id
    }

    deinit {
        unregister()
        Self.handlers.removeValue(forKey: id)
    }

    @discardableResult
    func register(preset: Preset) -> Bool {
        if preset.isDisabled {
            unregister()
            return true
        }
        return register(modifiers: preset.modifiers, keyCode: preset.keyCode)
    }

    @discardableResult
    func register(modifiers: UInt32, keyCode: UInt32 = UInt32(kVK_Space)) -> Bool {
        unregister()
        if !Self.handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hkID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hkID
                )
                if status == noErr {
                    let pressedID = hkID.id
                    DispatchQueue.main.async { HotKey.handlers[pressedID]?() }
                }
                return noErr
            }, 1, &spec, nil, nil)
            Self.handlerInstalled = true
        }
        let hkID = EventHotKeyID(signature: OSType(0x4D594355), id: id)   // 'MYCU'
        return RegisterEventHotKey(keyCode, modifiers, hkID, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
