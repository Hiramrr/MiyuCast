import Foundation

/// Coding agents tag what they start: T3 Code puts `T3CODE_THREAD_ID` in the environment and, when
/// that agent's session stops, SIGKILLs every process started meanwhile that carries the tag.
/// `open` hands the caller's environment to the app it launches, so a MiyuCast installed by an
/// agent (`./build.sh install`) inherited the tag and was killed a couple of minutes later.
///
/// Before anything else runs, the app re-executes itself once without those variables. `execve`
/// keeps the pid but replaces the environment that `ps -E` reports, so MiyuCast outlives whoever
/// launched it, and the apps it opens don't inherit the tag either.
enum AgentEnvironment {
    private static let prefixes = ["T3CODE_", "CLAUDE", "CODEX_"]

    private static func isAgentKey(_ key: String) -> Bool {
        prefixes.contains { key.hasPrefix($0) }
    }

    static func detachIfTagged() {
        let env = ProcessInfo.processInfo.environment
        guard env.keys.contains(where: isAgentKey), let exe = Bundle.main.executablePath else { return }
        var argv: [UnsafeMutablePointer<CChar>?] = CommandLine.arguments.map { strdup($0) } + [nil]
        var envp: [UnsafeMutablePointer<CChar>?] =
            env.filter { !isAgentKey($0.key) }.map { strdup("\($0.key)=\($0.value)") } + [nil]
        execve(exe, &argv, &envp)
        // Only reached if execve failed: keep running with the tagged environment.
    }
}
