import AppKit

/// Creates the launcher window on demand and destroys it after a while hidden, so an idle
/// MiyuCast holds no window surfaces at all. Re-creating it takes a few milliseconds.
final class LauncherHost {
    private let engine: SearchEngine
    private let clipboard: ClipboardStore
    private let agents: AgentMonitor
    private var current: LauncherController?
    private var releaseTimer: Timer?
    private var memoryReliefTimer: DispatchSourceTimer?

    static let releaseDelay: TimeInterval = 20
    /// The release does not need to be punctual: let macOS fire it together with other timers.
    static let releaseTolerance: TimeInterval = 5

    init(engine: SearchEngine, clipboard: ClipboardStore, agents: AgentMonitor) {
        self.engine = engine
        self.clipboard = clipboard
        self.agents = agents
        NotificationCenter.default.addObserver(forName: Appearance.didChange, object: nil, queue: .main) { [weak self] note in
            self?.rebuild(reopen: note.userInfo?["reopen"] as? Bool ?? false)
        }
    }

    /// The theme or layout changed: throw the window away; the next show builds a new one.
    private func rebuild(reopen: Bool) {
        let wasVisible = isVisible
        let wasClipboard = current?.isClipboardMode ?? false
        let wasAgents = current?.isAgentsMode ?? false
        let wasApps = current?.isAppsMode ?? false
        current?.hide()
        release()
        IconCache.shared.purge()
        if reopen || wasVisible {
            DispatchQueue.main.async {
                if wasClipboard { self.showClipboard() }
                else if wasAgents { self.showAgents() }
                else if wasApps { self.showApps() }
                else { self.show() }
            }
        }
    }

    var controller: LauncherController {
        releaseTimer?.invalidate()
        cancelMemoryRelief()
        if let c = current { return c }
        let c = LauncherController(engine: engine, clipboard: clipboard, agents: agents)
        c.onHide = { [weak self] in self?.scheduleRelease() }
        current = c
        return c
    }

    var isVisible: Bool { current?.isVisible ?? false }

    func show() { controller.show() }

    func showClipboard() { controller.showClipboard(returnToSearch: false) }

    func showAgents() { controller.showAgents(returnToSearch: false) }

    func showApps() { controller.showApps(returnToSearch: false) }

    func toggle() {
        if let c = current, c.isVisible {
            if c.isSubmode { c.show() } else { c.hide() }
        } else {
            show()
        }
    }

    func toggleClipboard() {
        if let c = current, c.isVisible, c.isClipboardMode {
            c.hide()
        } else {
            showClipboard()
        }
    }

    func release() {
        releaseTimer?.invalidate()
        releaseTimer = nil
        guard let c = current, !c.isVisible else { return }
        c.close()
        current = nil
        IconCache.shared.purge()
        Candy.purgeCache()
        scheduleMemoryRelief()
    }

    private func scheduleMemoryRelief() {
        cancelMemoryRelief()
        // Run idle heap compaction on the .background queue with generous leeway so it
        // executes on efficiency cores without waking the .userInteractive main thread.
        let timer = DispatchSource.makeTimerSource(queue: WorkQueues.maintenance)
        timer.schedule(deadline: .now() + .milliseconds(200), leeway: .milliseconds(500))
        timer.setEventHandler { [weak timer] in
            timer?.cancel()
            malloc_zone_pressure_relief(nil, 0)
        }
        memoryReliefTimer = timer
        timer.resume()
    }

    private func cancelMemoryRelief() {
        memoryReliefTimer?.cancel()
        memoryReliefTimer = nil
    }

    deinit {
        memoryReliefTimer?.cancel()
    }

    private func scheduleRelease() {
        releaseTimer?.invalidate()
        releaseTimer = Timer.scheduledTimer(withTimeInterval: Self.releaseDelay, repeats: false) { [weak self] _ in
            self?.release()
        }
        releaseTimer?.tolerance = Self.releaseTolerance
    }
}
