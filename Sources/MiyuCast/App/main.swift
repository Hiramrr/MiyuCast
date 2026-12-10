import AppKit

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

let launchMode = LaunchMode(arguments: args)
if case .app = launchMode { AgentEnvironment.detachIfTagged() }

let app = NSApplication.shared
let delegate = AppDelegate(mode: launchMode)
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
