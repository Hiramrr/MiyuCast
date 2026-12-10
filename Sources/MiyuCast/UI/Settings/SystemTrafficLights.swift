import AppKit

/// The real macOS close / minimize / zoom buttons for a window that draws its own title bar.
/// `NSWindow.standardWindowButton(_:for:)` hands out the system's own buttons, so they look and
/// animate exactly like every other window (accent, inactive gray, the ×/−/+ on hover).
final class SystemTrafficLights: NSView {
    var onClose: (() -> Void)?
    var onMinimize: (() -> Void)?

    private var buttons: [NSButton] = []
    private var mouseInside = false { didSet { buttons.forEach { $0.needsDisplay = true } } }
    private var tracking: NSTrackingArea?

    /// Width of the three buttons with the system's 6pt gaps.
    static let size = NSSize(width: 54, height: 16)

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        let kinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        for (i, kind) in kinds.enumerated() {
            guard let b = NSWindow.standardWindowButton(kind, for: style) else { continue }
            b.setFrameOrigin(NSPoint(x: CGFloat(i) * 20, y: 0))
            b.target = self
            b.action = #selector(pressed(_:))
            b.tag = i
            b.isEnabled = kind != .zoomButton   // fixed-size window: zoom stays gray, as in macOS
            addSubview(b)
            buttons.append(b)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func pressed(_ sender: NSButton) {
        if sender.tag == 0 { onClose?() } else if sender.tag == 1 { onMinimize?() }
    }

    // The buttons ask their superview whether the pointer is over the group to show ×/−/+.
    @objc func _mouseInGroup(_ button: NSButton) -> Bool { mouseInside }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { mouseInside = true }
    override func mouseExited(with event: NSEvent) { mouseInside = false }

    // Active / inactive window: the buttons turn gray when the window loses focus.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(keyChanged), name: name, object: window)
        }
    }

    @objc private func keyChanged() { buttons.forEach { $0.needsDisplay = true } }
}
