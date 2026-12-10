import AppKit
import Foundation
import MiyuCore

/// The main thread owns the snapshot and timer. SQLite reads run on `WorkQueues.agents`.
final class AgentMonitor {
    /// Threads as shown: a read "Terminó" appears as "Listo".
    private(set) var threads: [AgentThread] = []
    private var loadedThreads: [AgentThread] = []
    private var readMarks = Preferences.t3CodeAgentReadMarks
    var onChange: (() -> Void)?

    private let reader: T3CodeAgentReader
    private let matcher = FuzzyMatcher()
    private var timer: Timer?
    private var refreshing = false
    // The stored flag records the urgency of the next refresh.
    private var pendingRefresh: Bool?
    private var discardRefresh = false

    init(reader: T3CodeAgentReader = T3CodeAgentReader()) {
        self.reader = reader
    }

    func refresh(urgent: Bool = false) {
        guard Preferences.t3CodeAgentsEnabled else {
            discardRefresh = refreshing
            pendingRefresh = nil
            updateThreads([])
            return
        }
        guard !refreshing else {
            pendingRefresh = urgent || pendingRefresh == true
            return
        }

        refreshing = true
        let work = DispatchWorkItem(qos: urgent ? .userInitiated : .unspecified,
                                    flags: urgent ? .enforceQoS : []) { [weak self, reader] in
            let threads = reader.loadThreads()
            DispatchQueue.main.async {
                self?.finishRefresh(threads)
            }
        }
        WorkQueues.agents.async(execute: work)
    }

    func refreshSync() {
        guard Preferences.t3CodeAgentsEnabled else {
            refresh()
            return
        }
        // The queued main-thread callback may still hold an older snapshot.
        discardRefresh = refreshing
        let threads = WorkQueues.agents.sync { reader.loadThreads() }
        updateThreads(threads)
    }

    private func finishRefresh(_ threads: [AgentThread]) {
        if !Preferences.t3CodeAgentsEnabled {
            pendingRefresh = nil
            updateThreads([])
        } else if !discardRefresh {
            updateThreads(threads)
        }

        refreshing = false
        discardRefresh = false
        if let pending = pendingRefresh {
            pendingRefresh = nil
            refresh(urgent: pending)
        }
    }

    private func updateThreads(_ loaded: [AgentThread], force: Bool = false) {
        loadedThreads = loaded
        let shown = loaded.map { t in
            t.status == .completedUnread && t.isCleared(by: readMarks[t.id]) ? t.with(status: .completed) : t
        }
        guard force || threads != shown else { return }
        threads = shown
        onChange?()
    }

    // MARK: - Read marks

    /// Hides threads from Recents until their agent moves on. Returns how many were marked.
    @discardableResult
    func markRead(ids: [String]) -> Int {
        let targets = loadedThreads.filter { ids.contains($0.id) }
        guard !targets.isEmpty else { return 0 }
        for t in targets { readMarks[t.id] = t.readMark }
        // Keep only marks of threads still listed, so the store stays small.
        let listed = Set(loadedThreads.map(\.id))
        readMarks = readMarks.filter { listed.contains($0.key) }
        Preferences.t3CodeAgentReadMarks = readMarks
        updateThreads(loadedThreads, force: true)   // the Recents slice changes even if no status does
        return targets.count
    }

    /// Everything currently in the Recents section.
    func markAllRecentsRead(now: Date = Date()) -> Int {
        markRead(ids: AgentThread.recentsSlice(from: loadedThreads, limit: loadedThreads.count, now: now,
                                               readMarks: readMarks).map(\.id))
    }

    func startPolling() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
        pendingRefresh = nil
    }

    deinit { timer?.invalidate() }

    func recentsThreads(limit: Int = Preferences.t3CodeAgentsMaxInRecents, now: Date = Date()) -> [AgentThread] {
        // Sliced from the threads as loaded (read marks match those statuses), shown as displayed.
        let shown = Dictionary(threads.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return AgentThread.recentsSlice(from: loadedThreads, limit: limit, now: now, readMarks: readMarks)
            .compactMap { shown[$0.id] }
    }

    func search(_ query: Query) -> [AgentThread] {
        if query.isEmpty { return threads.sorted(by: AgentThread.sortsBefore) }

        var scored: [(thread: AgentThread, score: Float)] = []
        for thread in threads {
            var best = matcher.score(query, SearchKey(thread.title))
            for alias in aliases(for: thread) {
                best = max(best, matcher.score(query, SearchKey(alias)) - 0.15)
            }
            if best > -.infinity { scored.append((thread, best)) }
        }
        return scored.sorted { a, b in
            if a.score != b.score { return a.score > b.score }
            return AgentThread.sortsBefore(a.thread, b.thread)
        }.map(\.thread)
    }

    func highlight(_ query: Query, title: String) -> Set<Int> {
        AgentThread.highlight(query, title: title, matcher: matcher)
    }

    func thread(forItemID id: String) -> AgentThread? {
        threads.first { $0.id == id }
    }

    func makeItem(for thread: AgentThread, now: Date = Date()) -> Item {
        Item(id: thread.id, title: thread.title, subtitle: thread.subtitle(now: now), kind: .agent,
             aliases: aliases(for: thread), icon: .agentProvider(provider: thread.provider, status: thread.status),
             action: .run { T3CodeAgentReader.openInT3Code(thread) }, path: thread.workspaceRoot,
             badgeOverride: thread.status.badgeLabel)
    }

    private func aliases(for thread: AgentThread) -> [String] {
        [thread.projectTitle, thread.status.badgeLabel, thread.providerDisplayName, thread.modelDisplayName, thread.branch, "t3code"]
            .compactMap { $0 }.filter { !$0.isEmpty }
    }

    static func statusColor(for status: AgentStatus) -> NSColor {
        switch status {
        case .needsAttention: return .systemOrange
        case .working: return .systemBlue
        case .failed: return .systemRed
        case .completedUnread: return .systemGreen
        case .completed: return .secondaryLabelColor
        }
    }
}
