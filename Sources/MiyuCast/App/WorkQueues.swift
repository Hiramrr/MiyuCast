import Foundation

/// Every background queue MiyuCast uses, with its quality of service in one place.
///
/// Policy (Apple's "Prioritize work with quality-of-service classes" / Energy Efficiency Guide):
/// - The main thread (`.userInteractive`) only turns keystrokes into results and draws them.
///   Nothing in the background runs at `.userInteractive`.
/// - `.userInitiated`: work the user is waiting for on screen right now (Spotlight results while
///   typing, icons and thumbnails of the visible rows, a system command they just ran).
/// - `.utility`: keeping the catalog fresh. The user may notice the result, never waits for it.
/// - `.background`: one-off housekeeping nobody sees; the system may defer it, run it on the
///   efficiency cores and throttle its I/O.
///
/// All queues are serial with `.workItem` autorelease frequency: each kind of work is ordered,
/// at most one thread per kind is busy, and temporary Objective-C objects drain after every task.
///
/// App Nap: MiyuCast does not call `ProcessInfo.beginActivity`. While the launcher is hidden the
/// app should nap; the hotkey (a Carbon event) still wakes it at once. Nothing here must finish
/// before a deadline: the history is written to UserDefaults on the main thread when the
/// launcher hides (cfprefsd persists it), and a throttled rescan just finishes a little later.
enum WorkQueues {
    /// Spotlight (MDQuery) searches run while the user types; results are awaited on screen.
    static let spotlight = DispatchQueue(
        label: "com.miyu.MiyuCast.spotlight",
        qos: .userInitiated,
        autoreleaseFrequency: .workItem
    )

    /// Icons and Quick Look thumbnails of the rows being drawn.
    static let icons = DispatchQueue(
        label: "com.miyu.MiyuCast.icons",
        qos: .userInitiated,
        autoreleaseFrequency: .workItem
    )

    /// Side preview panel (Quick Look thumbnail + metadata) for the selected file. Kept separate
    /// from `icons` so the active preview is never blocked behind a batch of row icons.
    static let preview = DispatchQueue(
        label: "com.miyu.MiyuCast.preview",
        qos: .userInitiated,
        autoreleaseFrequency: .workItem
    )

    /// System commands the user just picked (AppleScript, pmset, screencapture…).
    static let systemActions = DispatchQueue(
        label: "com.miyu.MiyuCast.system-actions",
        qos: .userInitiated,
        autoreleaseFrequency: .workItem
    )

    /// Rescanning installed apps and dropping remembered files that were deleted. Automatic
    /// refreshes run at `.utility`; explicit "Reindexar apps" or a cold empty catalog elevates
    /// the work item to `.userInitiated` via `runCatalog(urgent: true)`.
    static let catalog = DispatchQueue(
        label: "com.miyu.MiyuCast.catalog",
        qos: .utility,
        autoreleaseFrequency: .workItem
    )

    /// Read-only queries to local agent state databases (T3 Code SQLite). Runs at `.utility`
    /// for periodic refreshes and elevates to `.userInitiated` when the launcher just opened.
    static let agents = DispatchQueue(
        label: "com.miyu.MiyuCast.agents",
        qos: .utility,
        autoreleaseFrequency: .workItem
    )

    /// Background housekeeping nobody waits for (importing legacy history, saving the disk
    /// catalog cache, idle malloc zone relief). Eligible for efficiency cores and I/O throttling.
    static let maintenance = DispatchQueue(
        label: "com.miyu.MiyuCast.maintenance",
        qos: .background,
        autoreleaseFrequency: .workItem
    )

    /// Helper processes started for a command the user chose (pmset, screencapture).
    static let processQoS: QualityOfService = .userInitiated

    /// Runs catalog work on `catalog`, elevating to `.userInitiated` (with `.enforceQoS` so GCD
    /// actually overrides the queue's `.utility` class) when the user explicitly asked for it or
    /// the catalog is still empty.
    static func runCatalog(urgent: Bool, _ work: @escaping () -> Void) {
        if urgent {
            catalog.async(qos: .userInitiated, flags: .enforceQoS, execute: work)
        } else {
            catalog.async(execute: work)
        }
    }
}
