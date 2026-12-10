import AppKit
import Foundation
import MiyuCore
import SQLite3

struct T3CodeAgentReader {
    private let databasePath: String
    private let environmentIDPath: String

    init(databasePath: String = "~/.t3/userdata/statev2.sqlite",
         environmentIDPath: String = "~/.t3/userdata/environment-id") {
        self.databasePath = (databasePath as NSString).expandingTildeInPath
        self.environmentIDPath = (environmentIDPath as NSString).expandingTildeInPath
    }

    func loadThreads(limit: Int = 40) -> [AgentThread] {
        guard limit > 0 else { return [] }
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(databasePath, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        defer { sqlite3_close(db) }
        guard opened == SQLITE_OK, sqlite3_busy_timeout(db, 150) == SQLITE_OK else { return [] }

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, Self.query, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_bind_int64(statement, 1, Int64(limit)) == SQLITE_OK else { return [] }

        let environmentID = try? String(contentsOfFile: environmentIDPath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let whole = ISO8601DateFormatter()

        func string(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }

        func date(_ column: Int32) -> Date? {
            guard let value = string(column) else { return nil }
            return fractional.date(from: value) ?? whole.date(from: value)
        }

        var threads: [AgentThread] = []
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW {
            if let id = string(0), let title = string(1), let provider = string(2), let updatedAt = date(3) {
                let settledAt = date(6)
                let lastVisitedAt = date(7)
                let status = AgentThread.classifyStatus(
                    lastRunStatus: string(8), pendingRequestCount: Int(sqlite3_column_int64(statement, 9)),
                    updatedAt: updatedAt, lastVisitedAt: lastVisitedAt, settledAt: settledAt
                )
                threads.append(AgentThread(
                    rawID: id, title: title, projectTitle: string(4), workspaceRoot: string(5),
                    provider: provider, model: string(11), branch: string(12),
                    status: status, pendingRequestKind: string(10),
                    lastUserPrompt: string(13), lastAssistantMessage: string(14),
                    planSteps: Self.planSteps(fromJSON: string(15)), updatedAt: updatedAt,
                    lastVisitedAt: lastVisitedAt, settledAt: settledAt,
                    environmentID: environmentID == "" ? nil : environmentID
                ))
            }
            result = sqlite3_step(statement)
        }
        return result == SQLITE_DONE ? threads : []
    }

    /// Steps of the latest run's plan, from the `steps` JSON array (`[{text, status}]`).
    static func planSteps(fromJSON json: String?) -> [AgentPlanStep] {
        guard let data = json?.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return array.compactMap { step in
            guard let text = step["text"] as? String else { return nil }
            return AgentPlanStep(text: text, status: step["status"] as? String ?? "pending")
        }
    }

    // Columns 11…15 feed the row's task line and the preview: model, branch, the last prompt
    // you wrote, the agent's latest non-empty reply (live while it streams) and the plan of the
    // latest run. Texts are clipped in SQL so a long reply never crosses into Swift whole.
    private static let query = """
        SELECT t.thread_id, t.title, t.default_provider, t.updated_at, p.title, p.workspace_root,
               json_extract(t.payload_json, '$.settledAt'),
               json_extract(t.payload_json, '$.lastVisitedAt'),
               lr.status,
               (SELECT COUNT(*) FROM orchestration_v2_projection_runtime_requests rr
                WHERE rr.thread_id = t.thread_id AND rr.status = 'pending'),
               (SELECT rr.kind FROM orchestration_v2_projection_runtime_requests rr
                WHERE rr.thread_id = t.thread_id AND rr.status = 'pending' ORDER BY rr.created_at DESC LIMIT 1),
               json_extract(t.payload_json, '$.modelSelection.model'),
               json_extract(t.payload_json, '$.branch'),
               (SELECT substr(json_extract(m.payload_json, '$.text'), 1, 600)
                FROM orchestration_v2_projection_messages m
                WHERE m.thread_id = t.thread_id AND m.role = 'user'
                  AND COALESCE(json_extract(m.payload_json, '$.createdBy'), 'user') = 'user'
                ORDER BY m.updated_at DESC, m.message_id DESC LIMIT 1),
               (SELECT substr(json_extract(m.payload_json, '$.text'), 1, 800)
                FROM orchestration_v2_projection_messages m
                WHERE m.thread_id = t.thread_id AND m.role = 'assistant'
                  AND length(trim(COALESCE(json_extract(m.payload_json, '$.text'), ''))) > 0
                ORDER BY m.created_at DESC, m.message_id DESC LIMIT 1),
               (SELECT json_extract(pl.payload_json, '$.steps') FROM orchestration_v2_projection_plans pl
                WHERE pl.thread_id = t.thread_id AND pl.run_id = lr.run_id
                ORDER BY pl.rowid DESC LIMIT 1)
        FROM orchestration_v2_projection_threads t
        LEFT JOIN projection_projects p ON p.project_id = t.project_id
        LEFT JOIN orchestration_v2_projection_runs lr ON lr.run_id = (
               SELECT r.run_id FROM orchestration_v2_projection_runs r
               WHERE r.thread_id = t.thread_id
               -- A message sent mid-turn leaves a cancelled run after the one still working.
               ORDER BY r.status = 'cancelled', r.ordinal DESC LIMIT 1)
        WHERE t.deleted_at IS NULL AND t.archived_at IS NULL
          AND json_extract(t.payload_json, '$.lineage.relationshipToParent') IS NULL
          AND COALESCE(json_extract(t.payload_json, '$.lineage.sideChat'), 0) = 0
        ORDER BY t.updated_at DESC LIMIT ?
        """

    static func openInT3Code(_: AgentThread) {
        let workspace = NSWorkspace.shared
        for app in workspace.runningApplications {
            let nameMatches = app.localizedName?.localizedCaseInsensitiveContains("T3 Code") == true
            let idMatches = app.bundleIdentifier?.localizedCaseInsensitiveContains("t3code") == true
            guard nameMatches || idMatches else { continue }
            if let url = app.bundleURL {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                workspace.openApplication(at: url, configuration: config)
                return
            }
            if app.activate(options: .activateIgnoringOtherApps) { return }
        }

        for path in ["/Applications/T3 Code (Nightly).app", "/Applications/T3 Code.app"] {
            if FileManager.default.fileExists(atPath: path), workspace.open(URL(fileURLWithPath: path)) { return }
        }
        if let url = URL(string: "t3code://app") { workspace.open(url) }
    }
}
