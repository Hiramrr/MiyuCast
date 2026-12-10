import Foundation

/// How the binary was started. Diagnostic modes run without the menu bar item or hotkey.
enum LaunchMode {
    case app
    case selfTest
    case snapshot(path: String, query: String)
    case snapshotSettings(path: String, section: String)

    init(arguments args: [String]) {
        if let i = args.firstIndex(of: "--snapshot-settings"), args.count > i + 1 {
            self = .snapshotSettings(path: args[i + 1], section: args.count > i + 2 ? args[i + 2] : "files")
        } else if let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 {
            self = .snapshot(path: args[i + 1], query: args.count > i + 2 ? args[i + 2] : "")
        } else if args.contains("--selftest") {
            self = .selfTest
        } else {
            self = .app
        }
    }
}
