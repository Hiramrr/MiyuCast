import Foundation

public enum AgentPlatform: String, Codable, Equatable, Sendable {
    case t3Code

    public var displayName: String { "T3 Code" }
}

public enum AgentStatus: Int, Codable, Equatable, Comparable, Sendable {
    case needsAttention = 0
    case working = 1
    case failed = 2
    case completedUnread = 3
    case completed = 4

    public static func < (lhs: AgentStatus, rhs: AgentStatus) -> Bool { lhs.rawValue < rhs.rawValue }

    public var badgeLabel: String {
        switch self {
        case .needsAttention: return "Necesita algo"
        case .working: return "Trabajando"
        case .failed: return "Error"
        case .completedUnread: return "Terminó"
        case .completed: return "Listo"
        }
    }

    public var isRelevantForRecents: Bool { self != .completed }
}

/// "Marked as read" in MiyuCast: the state a thread was in when you dismissed it from Recents.
/// It stays dismissed until the agent moves on (new status, or a newer update while it waits or
/// after it finished). Stored locally; T3 Code's own database is never written.
public struct AgentReadMark: Codable, Equatable, Sendable {
    public let status: AgentStatus
    public let updatedAt: Date

    public init(status: AgentStatus, updatedAt: Date) {
        self.status = status
        self.updatedAt = updatedAt
    }
}

public struct AgentPlanStep: Equatable, Sendable {
    public let text: String
    public let status: String

    public init(text: String, status: String) {
        self.text = text
        self.status = status
    }

    public var isCompleted: Bool { status == "completed" || status == "done" }
    public var isInProgress: Bool { status == "in_progress" || status == "running" }
}

public struct AgentThread: Equatable, Identifiable, Sendable {
    public var id: String { "agent:t3code:\(rawID)" }
    public let rawID: String
    public let platform: AgentPlatform
    public let title: String
    public let projectTitle: String?
    public let workspaceRoot: String?
    public let provider: String
    public let model: String?
    public let branch: String?
    public let status: AgentStatus
    public let pendingRequestKind: String?
    public let lastUserPrompt: String?
    public let lastAssistantMessage: String?
    public let planSteps: [AgentPlanStep]
    public let updatedAt: Date
    public let lastVisitedAt: Date?
    public let settledAt: Date?
    public let environmentID: String?

    public init(rawID: String, platform: AgentPlatform = .t3Code, title: String,
                projectTitle: String?, workspaceRoot: String?, provider: String,
                model: String? = nil, branch: String? = nil,
                status: AgentStatus, pendingRequestKind: String?,
                lastUserPrompt: String? = nil, lastAssistantMessage: String? = nil,
                planSteps: [AgentPlanStep] = [],
                updatedAt: Date, lastVisitedAt: Date?, settledAt: Date?,
                environmentID: String?) {
        self.rawID = rawID
        self.platform = platform
        self.title = title
        self.projectTitle = projectTitle
        self.workspaceRoot = workspaceRoot
        self.provider = provider
        self.model = model
        self.branch = branch
        self.status = status
        self.pendingRequestKind = pendingRequestKind
        self.lastUserPrompt = lastUserPrompt
        self.lastAssistantMessage = lastAssistantMessage
        self.planSteps = planSteps
        self.updatedAt = updatedAt
        self.lastVisitedAt = lastVisitedAt
        self.settledAt = settledAt
        self.environmentID = environmentID
    }

    public var readMark: AgentReadMark { AgentReadMark(status: status, updatedAt: updatedAt) }

    /// True while `mark` still describes this thread. A working agent stays dismissed until its
    /// status changes (it updates constantly); any other state until the thread updates again.
    public func isCleared(by mark: AgentReadMark?) -> Bool {
        guard let mark, mark.status == status else { return false }
        if status == .working { return true }
        return updatedAt.timeIntervalSince(mark.updatedAt) <= 1
    }

    /// The same thread with another status (a read "Terminó" shows as "Listo").
    public func with(status newStatus: AgentStatus) -> AgentThread {
        AgentThread(rawID: rawID, platform: platform, title: title, projectTitle: projectTitle,
                    workspaceRoot: workspaceRoot, provider: provider, model: model, branch: branch,
                    status: newStatus, pendingRequestKind: pendingRequestKind, lastUserPrompt: lastUserPrompt,
                    lastAssistantMessage: lastAssistantMessage, planSteps: planSteps, updatedAt: updatedAt,
                    lastVisitedAt: lastVisitedAt, settledAt: settledAt, environmentID: environmentID)
    }

    public static func classifyStatus(lastRunStatus: String?, pendingRequestCount: Int, updatedAt: Date,
                                      lastVisitedAt: Date?, settledAt: Date?) -> AgentStatus {
        if pendingRequestCount > 0 { return .needsAttention }
        switch lastRunStatus {
        case "waiting": return .needsAttention
        case "running", "starting", "preparing", "queued": return .working
        case "failed": return .failed
        case "completed":
            if settledAt != nil { return .completed }
            if let lastVisitedAt, updatedAt.timeIntervalSince(lastVisitedAt) <= 1 { return .completed }
            return .completedUnread
        default: return .completed
        }
    }

    public static func recentsSlice(from threads: [AgentThread], limit: Int, now: Date,
                                    readMarks: [String: AgentReadMark] = [:]) -> [AgentThread] {
        let recent = threads.filter { !$0.isCleared(by: readMarks[$0.id]) }.filter {
            $0.status.isRelevantForRecents || ($0.settledAt == nil && now.timeIntervalSince($0.updatedAt) <= 1800)
        }.sorted(by: sortsBefore)
        return Array(recent.prefix(max(0, limit)))
    }

    package static func sortsBefore(_ a: AgentThread, _ b: AgentThread) -> Bool {
        if a.status != b.status { return a.status < b.status }
        return a.updatedAt > b.updatedAt
    }

    package static func highlight(_ query: Query, title: String, matcher: FuzzyMatcher) -> Set<Int> {
        guard !query.isEmpty else { return [] }
        let bytes = matcher.positions(query, SearchKey(title))
        return Ranker.characterIndices(ofBytes: bytes, in: title)
    }

    public func relativeTime(now: Date) -> String {
        let seconds = now.timeIntervalSince(updatedAt)
        if seconds < 45 { return "ahora" }
        if seconds < 3600 { return "hace \(max(1, Int(seconds / 60))) min" }
        if seconds < 86400 { return "hace \(Int(seconds / 3600)) h" }
        return "hace \(Int(seconds / 86400)) d"
    }

    /// The plan step the agent is on, with its position ("Paso 3/5"), while it is working.
    public var currentStepLine: String? {
        guard status == .working || status == .needsAttention,
              let index = planSteps.firstIndex(where: \.isInProgress),
              let text = Self.cleanSnippet(planSteps[index].text, maxLength: 90) else { return nil }
        return "Paso \(index + 1)/\(planSteps.count) · \(text)"
    }

    /// One line about what the agent is doing (working), asking (needs attention) or answered
    /// (finished, failed). `nil` when the thread has no text to show.
    public var taskLine: String? {
        // Short enough that the project and time after it usually stay visible in the row.
        let reply = lastAssistantMessage.flatMap { Self.cleanSnippet($0, maxLength: 80) }
        let prompt = lastUserPrompt.flatMap { Self.cleanSnippet($0, maxLength: 80) }
        switch status {
        case .working:
            return currentStepLine ?? reply ?? prompt
        case .needsAttention:
            guard let detail = pendingDetail else { return nil }
            guard let said = reply ?? prompt else { return detail.prefix(1).uppercased() + detail.dropFirst() }
            return detail.prefix(1).uppercased() + detail.dropFirst() + ": " + said
        case .failed, .completedUnread, .completed:
            return reply ?? prompt
        }
    }

    /// Kept for callers that want the short "what" without the status wording.
    public var activeTaskSummary: String? { taskLine }

    public func subtitle(now: Date) -> String {
        if let task = taskLine {
            return [task, projectTitle, relativeTime(now: now)]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return [projectTitle, platform.displayName, pendingDetail, relativeTime(now: now)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Plan as a checklist: ✓ done, ▸ in progress, ○ pending.
    public var planChecklist: String? {
        guard !planSteps.isEmpty else { return nil }
        return planSteps.compactMap { step in
            guard let text = Self.cleanSnippet(step.text, maxLength: 120) else { return nil }
            let mark = step.isCompleted ? "✓" : step.isInProgress ? "▸" : "○"
            return "\(mark) \(text)"
        }.joined(separator: "\n")
    }

    public func previewText(now: Date) -> String {
        var lines = ["Estado: \(status.badgeLabel)"]
        if let pendingDetail { lines.append("Solicitud: \(pendingDetail)") }
        if let projectTitle, !projectTitle.isEmpty { lines.append("Proyecto: \(projectTitle)") }
        var agent = providerDisplayName
        if let modelLabel = modelDisplayName { agent += " · \(modelLabel)" }
        lines.append("Agente: \(agent)")
        if let branch, !branch.isEmpty { lines.append("Rama: \(branch)") }
        lines.append("Actualizado: \(relativeTime(now: now))")
        if let workspaceRoot, !workspaceRoot.isEmpty { lines.append("Carpeta: \(workspaceRoot)") }
        if let prompt = lastUserPrompt.flatMap({ Self.cleanSnippet($0, maxLength: 400) }) {
            lines.append("")
            lines.append("Pediste:")
            lines.append(prompt)
        }
        if let checklist = planChecklist {
            lines.append("")
            lines.append("Plan:")
            lines.append(checklist)
        }
        if let reply = lastAssistantMessage.flatMap({ Self.cleanSnippet($0, maxLength: 600) }) {
            lines.append("")
            lines.append(status == .working ? "Ahora:" : "Respuesta:")
            lines.append(reply)
        }
        return lines.joined(separator: "\n")
    }

    public static func recentsStatusSummary(for threads: [AgentThread]) -> String? {
        guard !threads.isEmpty else { return nil }
        let counts = Dictionary(grouping: threads, by: \.status).mapValues(\.count)
        let waiting = counts[.needsAttention, default: 0]
        let working = counts[.working, default: 0]
        let failed = counts[.failed, default: 0]
        let finished = counts[.completedUnread, default: 0] + counts[.completed, default: 0]
        var parts: [String] = []
        if waiting > 0 { parts.append("\(waiting) esperando") }
        if working > 0 { parts.append("\(working) trabajando") }
        if failed > 0 { parts.append("\(failed) con error") }
        if finished > 0 { parts.append(finished == 1 ? "1 terminó" : "\(finished) terminaron") }
        return parts.joined(separator: " · ")
    }

    public var pendingDetail: String? {
        guard status == .needsAttention else { return nil }
        switch pendingRequestKind {
        case "command": return "espera aprobación"
        case "user_input": return "pregunta pendiente"
        default: return "espera respuesta"
        }
    }

    public var providerDisplayName: String {
        switch provider.lowercased() {
        case "codex", "openai": return "Codex"
        case "claudeagent", "claude": return "Claude"
        case "gemini": return "Gemini"
        case "copilot", "github-copilot": return "Copilot"
        case "opencode": return "OpenCode"
        case "antigravity": return "Antigravity"
        case "muse": return "Muse"
        case "": return "T3 Code"
        default: return provider
        }
    }

    public var modelDisplayName: String? {
        guard let raw = model?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let base = raw.split(separator: "/").last.map(String.init) ?? raw
        let lower = base.lowercased()
        if lower.hasPrefix("claude-") {
            let parts = base.dropFirst("claude-".count).split(separator: "-")
            if parts.count >= 3, parts[parts.count - 2].allSatisfy(\.isNumber), parts[parts.count - 1].allSatisfy(\.isNumber) {
                let family = parts[0..<(parts.count - 2)].map { $0.capitalized }.joined(separator: " ")
                return "\(family) \(parts[parts.count - 2]).\(parts[parts.count - 1])"
            }
            return parts.map { $0.capitalized }.joined(separator: " ")
        }
        if lower.hasPrefix("gpt-") {
            let parts = base.dropFirst("gpt-".count).split(separator: "-")
            guard let version = parts.first else { return base.uppercased() }
            let rest = parts.dropFirst().map { $0.capitalized }.joined(separator: " ")
            return rest.isEmpty ? "GPT-\(version)" : "GPT-\(version) \(rest)"
        }
        if lower.hasPrefix("gemini-") {
            return base.split(separator: "-").map { token in
                token.allSatisfy({ $0.isNumber || $0 == "." }) ? String(token) : token.capitalized
            }.joined(separator: " ")
        }
        return base
    }

    /// Cleans markdown noise and collapses whitespace for compact display.
    public static func cleanSnippet(_ raw: String, maxLength: Int = 180) -> String? {
        var text = raw.replacingOccurrences(of: "\r", with: "\n")
        // Replace markdown links [label](url) with just label
        if let regex = try? NSRegularExpression(pattern: "\\[([^\\]]+)\\]\\([^)]+\\)") {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "$1")
        }
        text = text.components(separatedBy: "\n").map { line in
            var l = Substring(line.trimmingCharacters(in: .whitespaces))
            while let first = l.first, "#>".contains(first) { l = l.dropFirst() }
            if l.hasPrefix("- ") || l.hasPrefix("* ") { l = l.dropFirst(2) }
            return String(l)
        }.joined(separator: "\n")
        text = text.replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
        let collapsed = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return nil }
        if collapsed.count <= maxLength { return collapsed }
        return String(collapsed.prefix(maxLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
