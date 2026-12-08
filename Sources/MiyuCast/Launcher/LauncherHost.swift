import AppKit

/// Creates the launcher window on demand and destroys it after a while hidden, so an idle
/// MiyuCast holds no window surfaces at all. Re-creating it takes a few milliseconds.
final class LauncherHost {
    private let engine: SearchEngine
    private var current: LauncherController?
    private var releaseTimer: Timer?

    static let releaseDelay: TimeInterval = 20
    /// The release does not need to be punctual: let macOS fire it together with other timers.
    static let releaseTolerance: TimeInterval = 5

    init(engine: SearchEngine) {
        self.engine = engine
        NotificationCenter.default.addObserver(forName: Appearance.didChange, object: nil, queue: .main) { [weak self] note in
            self?.rebuild(reopen: note.userInfo?["reopen"] as? Bool ?? false)
        }
    }

    /// The theme or layout changed: throw the window away; the next show builds a new one.
    private func rebuild(reopen: Bool) {
        let wasVisible = isVisible
        current?.hide()
        release()
        IconCache.shared.purge()
        if reopen || wasVisible { DispatchQueue.main.async { self.show() } }
    }

    var controller: LauncherController {
        releaseTimer?.invalidate()
        if let c = current { return c }
        let c = LauncherController(engine: engine)
        c.onHide = { [weak self] in self?.scheduleRelease() }
        current = c
        return c
    }

    var isVisible: Bool { current?.isVisible ?? false }

    func show() { controller.show() }

    func toggle() {
        if let c = current, c.isVisible { c.hide() } else { show() }
    }

    func release() {
        guard let c = current, !c.isVisible else { return }
        c.panel.close()
        current = nil
        IconCache.shared.purge()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { malloc_zone_pressure_relief(nil, 0) }
    }

    private func scheduleRelease() {
        releaseTimer?.invalidate()
        releaseTimer = Timer.scheduledTimer(withTimeInterval: Self.releaseDelay, repeats: false) { [weak self] _ in
            self?.release()
        }
        releaseTimer?.tolerance = Self.releaseTolerance
    }
}
