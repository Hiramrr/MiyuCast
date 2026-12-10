import Foundation
import Testing
@testable import MiyuCore

@Suite struct AgentThreadTests {
    private let now = Date(timeIntervalSince1970: 200_000)

    @Test(arguments: ["waiting", "running", "starting", "preparing", "queued", "failed", "completed",
                      "interrupted", "cancelled", nil] as [String?])
    func pendingRequestTakesPriority(over runStatus: String?) {
        #expect(classify(runStatus, pending: 1, visited: now, settled: now) == .needsAttention)
    }

    @Test func waitingRunNeedsAttentionWithoutPendingRequest() {
        #expect(classify("waiting") == .needsAttention)
    }

    @Test(arguments: ["running", "starting", "preparing", "queued"])
    func activeRunIsWorking(_ runStatus: String) {
        #expect(classify(runStatus) == .working)
    }

    @Test func failedRunKeepsItsStatusAfterVisitAndSettlement() {
        #expect(classify("failed", visited: now, settled: now) == .failed)
    }

    @Test func completedRunIsUnreadUntilVisitedOrSettled() {
        #expect(classify("completed") == .completedUnread)
        #expect(classify("completed", visited: now.addingTimeInterval(-1.01)) == .completedUnread)
        #expect(classify("completed", visited: now.addingTimeInterval(-1)) == .completed)
        #expect(classify("completed", visited: now) == .completed)
        #expect(classify("completed", visited: now.addingTimeInterval(5)) == .completed)
        #expect(classify("completed", settled: now) == .completed)
    }

    @Test(arguments: ["interrupted", "cancelled", "unknown", nil] as [String?])
    func otherRunStatusesAreCompleted(_ runStatus: String?) {
        #expect(classify(runStatus) == .completed)
    }

    @Test func recentsPrioritizeStatusThenNewestAndLimitCompletedThreadsToThirtyMinutes() {
        let threads = [
            thread("outside-window", status: .completed, age: 1801),
            thread("unread", status: .completedUnread, age: 2500),
            thread("window-edge", status: .completed, age: 1800),
            thread("settled", status: .completed, age: 10, settled: now),
            thread("working", status: .working, age: 4000),
            thread("older-request", status: .needsAttention, age: 3600),
            thread("recent-request", status: .needsAttention, age: 200),
            thread("failed", status: .failed, age: 3000),
            thread("recent-completion", status: .completed, age: 30),
        ]

        #expect(AgentThread.recentsSlice(from: threads, limit: 10, now: now).map(\.rawID) == [
            "recent-request", "older-request", "working", "failed", "unread", "recent-completion", "window-edge",
        ])
        #expect(AgentThread.recentsSlice(from: threads, limit: 2, now: now).map(\.rawID) == [
            "recent-request", "older-request",
        ])
        #expect(AgentThread.recentsSlice(from: threads, limit: 0, now: now).isEmpty)
        #expect(AgentThread.recentsSlice(from: threads, limit: -1, now: now).isEmpty)
    }

    @Test func subtitleLeadsWithPendingRequest() {
        let approval = thread(status: .needsAttention, age: 120, project: "MiyuCast", request: "command")
        let question = thread(status: .needsAttention, project: "", request: "user_input")
        let waiting = thread(status: .needsAttention, request: "other")
        let waitingWithoutRequest = thread(status: .needsAttention)
        let working = thread(status: .working, request: "command")

        #expect(approval.subtitle(now: now) == "Espera aprobación · MiyuCast · hace 2 min")
        #expect(question.subtitle(now: now) == "Pregunta pendiente · ahora")
        #expect(waiting.subtitle(now: now) == "Espera respuesta · ahora")
        #expect(waitingWithoutRequest.subtitle(now: now) == waiting.subtitle(now: now))
        #expect(working.subtitle(now: now) == "T3 Code · ahora")
    }

    @Test func relativeTimeUsesCompactSpanishUnits() {
        #expect(thread(age: -1).relativeTime(now: now) == "ahora")
        #expect(thread(age: 44.9).relativeTime(now: now) == "ahora")
        #expect(thread(age: 45).relativeTime(now: now) == "hace 1 min")
        #expect(thread(age: 3599).relativeTime(now: now) == "hace 59 min")
        #expect(thread(age: 3600).relativeTime(now: now) == "hace 1 h")
        #expect(thread(age: 86399).relativeTime(now: now) == "hace 23 h")
        #expect(thread(age: 86400).relativeTime(now: now) == "hace 1 d")
        #expect(thread(age: 172800).relativeTime(now: now) == "hace 2 d")
    }

    @Test func previewShowsStatusAndAvailableThreadDetails() {
        let approval = thread(status: .needsAttention, age: 120, project: "MiyuCast",
                              workspace: "/tmp/MiyuCast", request: "command")
        #expect(approval.previewText(now: now) == """
            Estado: Necesita algo
            Solicitud: espera aprobación
            Proyecto: MiyuCast
            Agente: Codex
            Actualizado: hace 2 min
            Carpeta: /tmp/MiyuCast
            """)
        #expect(thread().previewText(now: now) == "Estado: Listo\nAgente: Codex\nActualizado: ahora")
    }

    @Test func recentsSummaryCountsOnlyPresentStatuses() {
        let waiting = thread(status: .needsAttention)
        let working = thread(status: .working)
        let failed = thread(status: .failed)
        let unread = thread(status: .completedUnread)
        let completed = thread(status: .completed)

        #expect(AgentThread.recentsStatusSummary(for: []) == nil)
        #expect(AgentThread.recentsStatusSummary(for: [working, waiting]) == "1 esperando · 1 trabajando")
        #expect(AgentThread.recentsStatusSummary(for: [unread]) == "1 terminó")
        #expect(AgentThread.recentsStatusSummary(for: [unread, completed]) == "2 terminaron")
        #expect(AgentThread.recentsStatusSummary(for: [unread, failed, working, waiting, waiting]) ==
                "2 esperando · 1 trabajando · 1 con error · 1 terminó")
    }

    @Test func agentIDsAreNamespacedAndOpeningDoesNotTeachFrecency() {
        #expect(thread("abc").id == "agent:t3code:abc")
        #expect(!ItemKind.agent.remembers)
    }

    @Test func highlightReturnsCharacterIndicesInUnicodeTitles() {
        let matcher = FuzzyMatcher()
        #expect(AgentThread.highlight(Query("cafe"), title: "☕ Café", matcher: matcher) == [2, 3, 4, 5])
        #expect(AgentThread.highlight(Query(""), title: "☕ Café", matcher: matcher).isEmpty)
    }

    private func classify(_ runStatus: String?, pending: Int = 0, visited: Date? = nil,
                          settled: Date? = nil) -> AgentStatus {
        AgentThread.classifyStatus(lastRunStatus: runStatus, pendingRequestCount: pending, updatedAt: now,
                                   lastVisitedAt: visited, settledAt: settled)
    }

    @Test func taskLineShowsWhatTheAgentIsDoing() {
        let steps = [AgentPlanStep(text: "Leer el código", status: "completed"),
                     AgentPlanStep(text: "Dibujar **íconos**", status: "in_progress"),
                     AgentPlanStep(text: "Probar", status: "pending")]
        let working = thread(status: .working, project: "MiyuCast", prompt: "hazlo", reply: "Ahora dibujo", steps: steps)
        #expect(working.taskLine == "Paso 2/3 · Dibujar íconos")
        #expect(working.subtitle(now: now) == "Paso 2/3 · Dibujar íconos · MiyuCast · ahora")

        let streaming = thread(status: .working, prompt: "arregla el borde", reply: "## Revisando\n`Composer.tsx`")
        #expect(streaming.taskLine == "Revisando Composer.tsx")

        let asking = thread(status: .needsAttention, request: "user_input", reply: "¿Opción 1 o 2?")
        #expect(asking.taskLine == "Pregunta pendiente: ¿Opción 1 o 2?")

        let done = thread(status: .completedUnread, prompt: "instala", reply: "Listo — **instalado**.")
        #expect(done.taskLine == "Listo — instalado.")
        #expect(thread(status: .failed, prompt: "compila").taskLine == "compila")

        // A finished run's old plan never shows as the current step.
        #expect(thread(status: .completed, reply: "Hecho", steps: steps).taskLine == "Hecho")
    }

    @Test func previewListsPromptPlanAndReply() {
        let steps = [AgentPlanStep(text: "Uno", status: "completed"), AgentPlanStep(text: "Dos", status: "in_progress"),
                     AgentPlanStep(text: "Tres", status: "pending")]
        let t = thread(status: .working, prompt: "haz algo", reply: "En eso", steps: steps)
        #expect(t.previewText(now: now) == """
            Estado: Trabajando
            Agente: Codex
            Actualizado: ahora

            Pediste:
            haz algo

            Plan:
            ✓ Uno
            ▸ Dos
            ○ Tres

            Ahora:
            En eso
            """)
    }

    @Test func readMarkHidesThreadUntilTheAgentMovesOn() {
        let done = thread("done", status: .completedUnread, age: 60)
        let mark = done.readMark
        #expect(done.isCleared(by: mark))
        #expect(!done.isCleared(by: nil))
        // A newer finish of the same thread shows again.
        #expect(!thread("done", status: .completedUnread, age: 0).isCleared(by: mark))
        // So does a change of status.
        #expect(!thread("done", status: .needsAttention, age: 60).isCleared(by: mark))

        // A working agent updates all the time: it stays hidden until its status changes.
        let working = thread("w", status: .working, age: 60)
        #expect(thread("w", status: .working, age: 0).isCleared(by: working.readMark))
        #expect(!thread("w", status: .completedUnread, age: 0).isCleared(by: working.readMark))

        let slice = AgentThread.recentsSlice(from: [done, working], limit: 5, now: now,
                                             readMarks: [done.id: mark])
        #expect(slice.map(\.rawID) == ["w"])
        #expect(done.with(status: .completed).status == .completed)
        #expect(done.with(status: .completed).title == done.title)
    }

    private func thread(_ id: String = "thread", status: AgentStatus = .completed, age: TimeInterval = 0,
                        project: String? = nil, workspace: String? = nil, request: String? = nil,
                        settled: Date? = nil, prompt: String? = nil, reply: String? = nil,
                        steps: [AgentPlanStep] = []) -> AgentThread {
        AgentThread(rawID: id, title: "Tarea", projectTitle: project, workspaceRoot: workspace,
                    provider: "codex", status: status, pendingRequestKind: request,
                    lastUserPrompt: prompt, lastAssistantMessage: reply, planSteps: steps,
                    updatedAt: now.addingTimeInterval(-age), lastVisitedAt: nil, settledAt: settled,
                    environmentID: nil)
    }
}
