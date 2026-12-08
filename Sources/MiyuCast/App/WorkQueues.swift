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
/// All queues are serial: each kind of work is ordered, and at most one thread per kind is busy.
///
/// App Nap: MiyuCast does not call `ProcessInfo.beginActivity`. While the launcher is hidden the
/// app should nap; the hotkey (a Carbon event) still wakes it at once. Nothing here must finish
/// before a deadline: the history is written to UserDefaults on the main thread when the
/// launcher hides (cfprefsd persists it), and a throttled rescan just finishes a little later.
enum WorkQueues {
    /// Spotlight (MDQuery) searches run while the user types; results are awaited on screen.
    static let spotlight = DispatchQueue(label: "com.miyu.MiyuCast.spotlight", qos: .userInitiated)

    /// Icons and Quick Look thumbnails of the rows being drawn.
    static let icons = DispatchQueue(label: "com.miyu.MiyuCast.icons", qos: .userInitiated)

    /// AppleScript commands the user just picked (empty trash, dark mode, restart…).
    static let systemActions = DispatchQueue(label: "com.miyu.MiyuCast.system-actions", qos: .userInitiated)

    /// Rescanning installed apps and dropping remembered files that were deleted. Runs when the
    /// launcher opens (results already on screen) or from "Reindexar apps".
    static let catalog = DispatchQueue(label: "com.miyu.MiyuCast.catalog", qos: .utility)

    /// One-off housekeeping at launch (importing the old file history).
    static let maintenance = DispatchQueue(label: "com.miyu.MiyuCast.maintenance", qos: .background)

    /// Helper processes started for a command the user chose (pmset, screencapture).
    static let processQoS: QualityOfService = .userInitiated
}
