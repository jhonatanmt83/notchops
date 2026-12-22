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

    /// A file sync suspends while it parses; hooks applied meanwhile must survive.
    @Test func fileSyncDoesNotOverwriteNewerHookState() async {
        var lost = 0
        for round in 0..<100 {
            let session = "\(id)-\(round)"
            await send(event("PreToolUse", "running_tool", session: session, tool: "Bash", toolUseId: "t"))
            let sync = Task {
                await store.process(.fileUpdated(FileUpdatePayload(
                    sessionId: session, cwd: "/tmp", messages: [], isIncremental: true,
                    completedToolIds: [], toolResults: [:], structuredResults: [:]
                )))
            }
            await Task.yield()
            await send(event("Stop", "waiting_for_input", session: session))
            await sync.value
            if await store.session(for: session)?.phase != .waitingForInput { lost += 1 }
        }
        #expect(lost == 0)
    }

    @Test func compactionWithoutPostCompactReturnsToWork() async {
        await send(event("PreCompact", "compacting", session: id), event("SessionStart", "compacted", session: id))
        #expect(await phase == .processing)
    }

    @Test func compactedDoesNotReopenAFinishedTurn() async {
        await send(event("UserPromptSubmit", "processing", session: id), event("Stop", "waiting_for_input", session: id))
        await send(event("SessionStart", "compacted", session: id))
        #expect(await phase == .waitingForInput)
    }

    @Test func otherAgentsDoNotHideAWaitingRequest() async {
        await send(
            event("UserPromptSubmit", "processing", session: id), event("Stop", "waiting_for_input", session: id),
            event("PermissionRequest", "waiting_for_approval", session: id, agent: "a1", tool: "Bash", toolUseId: "t1")
        )
        await send(event("PreToolUse", "running_tool", session: id, agent: "a2"))
        await store.process(.hookReceived(HookEvent(
            sessionId: id, cwd: "/tmp", event: "Notification", status: "waiting_for_input", pid: nil, tty: nil,
            tool: nil, toolInput: nil, toolUseId: nil, notificationType: "idle_prompt", message: nil
        )))
        #expect(await phase?.isWaitingForApproval == true)
        await send(event("PostToolUse", "processing", session: id, agent: "a1", toolUseId: "t1"))
        #expect(await phase == .processing)
    }

    /// A click meant for one request must never answer the one that replaced it.
    @Test func answersOnlyReachTheRequestThatWasShown() async {
        await send(
            event("PermissionRequest", "waiting_for_approval", session: id, tool: "Bash", toolUseId: "seen"),
            event("PostToolUse", "processing", session: id, toolUseId: "seen"),
            event("PermissionRequest", "waiting_for_approval", session: id, tool: "Bash", toolUseId: "newer")
        )
        #expect(await store.isWaiting(sessionId: id, toolUseId: "newer"))
        #expect(await store.isWaiting(sessionId: id, toolUseId: "seen") == false)
    }

    @Test func requestWithLocalIdReturnsAfterAnother() async {
        let local = HookSocketServer.localIdPrefix + "1"
        await send(
            event("PermissionRequest", "waiting_for_approval", session: id, tool: "Edit", toolUseId: local),
            event("PermissionRequest", "waiting_for_approval", session: id, tool: "Bash", toolUseId: "t2")
        )
        await store.process(.permissionApproved(sessionId: id, toolUseId: "t2"))
        #expect(await store.session(for: id)?.activePermission?.toolUseId == local)
    }

    /// The lost connection is noticed up to a second later, maybe after the result.
    @Test func lateDisconnectKeepsTheResult() async {
        await send(
            event("PreToolUse", "running_tool", session: id, tool: "Bash", toolUseId: "t1"),
            event("PermissionRequest", "waiting_for_approval", session: id, tool: "Bash", toolUseId: "t1"),
            event("PostToolUse", "processing", session: id, tool: "Bash", toolUseId: "t1")
        )
        await store.process(.permissionSocketFailed(sessionId: id, toolUseId: "t1"))
        let item = await store.session(for: id)?.chatItems.first { $0.id == "t1" }
        guard case .toolCall(let tool) = item?.type else {
            Issue.record("The tool is missing")
            return
        }
        #expect(tool.status == .success)
    }
}
