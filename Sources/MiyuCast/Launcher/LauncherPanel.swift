import AppKit

/// Borderless floating panel that can take keyboard focus without activating the app
/// and lets the controller see key presses before the text field does.
final class LauncherPanel: NSPanel {
    var keyHandler: ((NSEvent) -> Bool)?
    /// Diagnostics (`--snapshot`, `--selftest`) turn this off so their windows never take the
    /// keyboard away from whatever the user is typing in.
    static var acceptsKeyboard = true

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.maxHeight),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { Self.acceptsKeyboard }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let h = keyHandler, h(event) { return }
        super.sendEvent(event)
    }
}
