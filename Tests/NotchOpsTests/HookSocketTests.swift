import Darwin
import Foundation
import Testing
@testable import NotchOps

/// Talks to the real socket server, on a private path.
@MainActor
@Suite(.serialized) struct HookSocketTests {
    let id = UUID().uuidString
    let store = SessionStore.shared
    let monitor: ClaudeSessionMonitor

    init() async throws {
        if getenv("NOTCHOPS_SOCKET") == nil {
            setenv("NOTCHOPS_SOCKET", "/tmp/notchops-test-\(getpid()).sock", 1)
        }
        try #require(HookSocketServer.socketPath != "/tmp/notchops.sock")
        monitor = ClaudeSessionMonitor()
        monitor.startMonitoring()
        try await waitUntil { access(HookSocketServer.socketPath, F_OK) == 0 }
    }

    private func waitUntil(_ condition: () async -> Bool) async throws {
        for _ in 0..<60 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("Timed out")
    }

    /// Sends a permission request the way the hook does and leaves it waiting.
    private func ask(_ toolUseId: String?) throws -> Int32 {
        let client = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(HookSocketServer.socketPath.utf8)) }
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(client, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        try #require(connected == 0)
        var body: [String: Any] = [
            "session_id": id, "cwd": "/tmp", "event": "PermissionRequest", "status": "waiting_for_approval",
            "tool": "Bash", "tool_input": ["command": "ls \(toolUseId ?? "")"],
        ]
        body["tool_use_id"] = toolUseId
        let data = try JSONSerialization.data(withJSONObject: body)
        _ = data.withUnsafeBytes { write(client, $0.baseAddress, data.count) }
        return client
    }

    private func reply(_ client: Int32) -> String {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let count = recv(client, &buffer, buffer.count, MSG_DONTWAIT)
        return count > 0 ? String(decoding: buffer[..<count], as: UTF8.self) : ""
    }

    @Test(arguments: ["seen", nil]) func requestAnsweredInTheTerminalGoesAway(toolUseId: String?) async throws {
        let client = try ask(toolUseId.map { "\(id)-\($0)" })
        try await waitUntil { await store.session(for: id)?.phase.isWaitingForApproval == true }
        try await Task.sleep(for: .milliseconds(1300))
        #expect(await store.session(for: id)?.phase.isWaitingForApproval == true, "a live request must stay")

        close(client)
        try await waitUntil { await store.session(for: id)?.phase == .processing }
        #expect(await store.session(for: id)?.pendingRequests.isEmpty == true)
    }

    @Test func repliesNeverReachAnotherRequest() async throws {
        let client = try ask("\(id)-new")
        defer { close(client) }
        try await waitUntil { await store.session(for: id)?.activePermission != nil }

        monitor.approvePermission(sessionId: id, toolUseId: "\(id)-old", always: true)
        monitor.denyPermission(sessionId: id, toolUseId: "\(id)-old", reason: nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect(reply(client).isEmpty)
        #expect(await store.session(for: id)?.activePermission?.toolUseId == "\(id)-new")

        monitor.approvePermission(sessionId: id, toolUseId: "\(id)-new")
        var answer = ""
        try await waitUntil { answer += reply(client); return !answer.isEmpty }
        #expect(answer.contains("allow"))
    }
}
