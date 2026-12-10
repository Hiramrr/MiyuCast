import Foundation

/// Low-level helpers the commands run.
enum SystemActions {
    static func shell(_ path: String, _ args: [String], delay: TimeInterval = 0) {
        let launch = {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            p.qualityOfService = WorkQueues.processQoS   // the user just asked for it
            try? p.run()
        }
        if delay > 0 {
            WorkQueues.systemActions.asyncAfter(deadline: .now() + delay, execute: launch)
        } else {
            WorkQueues.systemActions.async(execute: launch)
        }
    }

    static func appleScript(_ src: String) {
        // Serial: NSAppleScript is not meant to run on several threads at once.
        WorkQueues.systemActions.async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
        }
    }

    static func lockScreen() {
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
        } else {
            shell("/usr/bin/pmset", ["displaysleepnow"])
        }
    }
}
