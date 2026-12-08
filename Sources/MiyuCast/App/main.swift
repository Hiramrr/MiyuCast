import AppKit

/// How the binary was started. Diagnostic modes run without the menu bar item or hotkey.
enum LaunchMode {
    case app
    case selfTest
    case snapshot(path: String, query: String)

    init(arguments args: [String]) {
        if let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 {
            self = .snapshot(path: args[i + 1], query: args.count > i + 2 ? args[i + 2] : "")
        } else if args.contains("--selftest") {
            self = .selfTest
        } else {
            self = .app
        }
    }
}

// Command-line tools that do not need the app running.
let args = CommandLine.arguments
if args.contains("--bench-core") {
    CoreBench.run()
    exit(0)
}
if args.contains("--bench") {
    Bench.run()
    exit(0)
}
if let i = args.firstIndex(of: "--iconset"), args.count > i + 1 {
    Iconset.write(to: args[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate(mode: LaunchMode(arguments: args))
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
