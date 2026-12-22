import Foundation
import Testing
@testable import NotchOps

private func event(
    _ name: String, _ status: String, session: String, agent: String? = nil, transcript: String? = nil,
    tool: String? = nil, input: [String: AnyCodable]? = nil, toolUseId: String? = nil
) -> HookEvent {
    HookEvent(
        sessionId: session, cwd: "/tmp", event: name, status: status, pid: nil, tty: nil, tool: tool,
        toolInput: input, toolUseId: toolUseId, notificationType: nil, message: nil,
        agentId: agent, transcriptPath: transcript
    )
}

@Suite struct SessionStoreTests {
    let id = UUID().uuidString
    let store = SessionStore.shared

    private func send(_ events: HookEvent...) async {
        for event in events { await store.process(.hookReceived(event)) }
    }

    private var phase: SessionPhase? {
        get async { await store.session(for: id)?.phase }
    }

    @Test(arguments: ["PostToolUse", "PostToolUseFailure", "SubagentStart", "SubagentStop", "PostCompact", "PermissionDenied"])
    func lateEventsDoNotReopenAFinishedTurn(name: String) async {
        await send(event("UserPromptSubmit", "processing", session: id), event("Stop", "waiting_for_input", session: id))
        await send(event(name, "processing", session: id))
        #expect(await phase == .waitingForInput)
    }

    @Test func subagentToolsDoNotReopenButMainToolsDo() async {
        await send(event("UserPromptSubmit", "processing", session: id), event("Stop", "waiting_for_input", session: id))
        await send(event("PreToolUse", "running_tool", session: id, agent: "a1"))
        #expect(await phase == .waitingForInput)
        await send(event("PreToolUse", "running_tool", session: id))
        #expect(await phase == .processing)
    }

    @Test func appLaunchedMidTurnShowsWork() async {
        await send(event("PostToolUse", "processing", session: id))
        #expect(await phase == .processing)
    }

    /// The reported bug: Stop never arrives, or a stray tool event follows it.
    @Test func transcriptCorrectsAStuckSession() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(id + ".jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        try #"{"type":"assistant","message":{"content":[]}}"#.write(to: url, atomically: true, encoding: .utf8)
        await send(event("PreToolUse", "running_tool", session: id, transcript: url.path))
        try await Task.sleep(for: .seconds(TurnState.settleTime + 0.2))

        await store.recheckAllSessions()
        #expect(await phase == .processing)

        try #"{"type":"system","subtype":"turn_duration","timestamp":"2026-01-01T10:00:00.000Z"}"#
            .write(to: url, atomically: true, encoding: .utf8)
        await store.recheckAllSessions()
        #expect(await phase == .waitingForInput)
    }

    @Test func queuedRequestKeepsItsInput() async {
        for (tool, command) in [("t1", "ls"), ("t2", "pwd")] {
            await send(
                event("PreToolUse", "running_tool", session: id, tool: "Bash", input: ["command": AnyCodable(command)], toolUseId: tool),
                event("PermissionRequest", "waiting_for_approval", session: id, tool: "Bash", input: ["command": AnyCodable(command)], toolUseId: tool)
            )
        }
        await store.process(.permissionApproved(sessionId: id, toolUseId: "t2"))
        #expect(await store.session(for: id)?.pendingToolInput == "ls")
    }
}
