import Carbon

/// System-wide hotkey through Carbon's RegisterEventHotKey: needs no Accessibility
/// permission and costs nothing while idle (no event tap).
final class HotKey {
    struct Preset {
        let title: String
        let modifiers: UInt32
    }

    static let presets: [Preset] = [
        Preset(title: "⌥ Espacio", modifiers: UInt32(optionKey)),
        Preset(title: "⌃ Espacio", modifiers: UInt32(controlKey)),
        Preset(title: "⌘ Espacio (desactiva antes el de Spotlight)", modifiers: UInt32(cmdKey)),
        Preset(title: "⌥⌘ Espacio", modifiers: UInt32(optionKey | cmdKey)),
    ]

    static var action: (() -> Void)?
    private static var handlerInstalled = false
    private var ref: EventHotKeyRef?

    @discardableResult
    func register(modifiers: UInt32, keyCode: UInt32 = UInt32(kVK_Space)) -> Bool {
        unregister()
        if !Self.handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { HotKey.action?() }
                return noErr
            }, 1, &spec, nil, nil)
            Self.handlerInstalled = true
        }
        let id = EventHotKeyID(signature: OSType(0x4D594355), id: 1)   // 'MYCU'
        return RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
