import Foundation
import Testing
@testable import NotchOps

@Suite struct AgentStepTests {
    private func tool(
        _ id: String, _ name: String, _ input: [String: String] = [:], _ status: ToolStatus = .success,
        result: ToolResultData? = nil, inner: [SubagentToolCall] = []
    ) -> ChatHistoryItem {
        ChatHistoryItem(id: id, type: .toolCall(ToolCallItem(
            name: name, input: input, status: status, result: nil, structuredResult: result, subagentTools: inner
        )), timestamp: Date())
    }

    private func user(_ text: String) -> ChatHistoryItem {
        ChatHistoryItem(id: UUID().uuidString, type: .user(text), timestamp: Date())
    }

    @Test func showsTheLatestStepsOfThisTurnOnly() {
        let items = [tool("old", "Read"), user("next")] + (1...6).map { tool("t\($0)", "Read") }
        #expect(AgentStep.latest(in: items, limit: 4).map(\.id) == ["t3", "t4", "t5", "t6"])
        #expect(AgentStep.latest(in: Array(items.prefix(3)), limit: 4).map(\.id) == ["t1"])
        #expect(AgentStep.latest(in: [tool("old", "Read"), user("next")], limit: 4).isEmpty)
    }

    @Test(arguments: [
        ("Bash", ["command": "cd /tmp && ls\npwd", "description": "List files"], "List files"),
        ("Bash", ["command": "cd /tmp && ls\npwd"], "Run cd /tmp && ls"),
        ("Read", ["file_path": "/a/b/View.swift"], "Read View.swift"),
        ("Edit", ["file_path": "/a/b/View.swift"], "Edit View.swift"),
        ("Grep", ["pattern": "foo", "path": "/a/b"], "Search foo"),
        ("WebFetch", ["url": "https://example.com/x", "prompt": "p"], "Fetch example.com"),
        ("Agent", ["description": "Map the code", "prompt": "p"], "Map the code"),
        ("Skill", ["skill": "init"], "Skill init"),
        ("Mystery", [:], "Mystery"),
    ] as [(String, [String: String], String)])
    func titles(name: String, input: [String: String], title: String) {
        #expect(AgentStep.latest(in: [tool("t", name, input)], limit: 1).first?.title == title)
    }

    @Test func editsCountTheirLines() {
        let patch = PatchHunk(oldStart: 1, oldLines: 2, newStart: 1, newLines: 3, lines: [" same", "-old", "+new", "+more"])
        let result = EditResult(
            filePath: "/a/View.swift", oldString: "", newString: "", replaceAll: false, userModified: false,
            structuredPatch: [patch]
        )
        let step = AgentStep.latest(in: [tool("t", "Edit", ["file_path": "/a/View.swift"], result: .edit(result))], limit: 1).first
        #expect(step?.added == 2)
        #expect(step?.removed == 1)
        #expect(AgentStep.latest(in: [tool("t", "Read")], limit: 1).first?.added == 0)
    }

    @Test func aRunningAgentShowsItsOwnCurrentStep() {
        let inner = SubagentToolCall(
            id: "i", name: "Read", input: ["file_path": "/a/Inner.swift"], status: .running, timestamp: Date()
        )
        let input = ["description": "Map the code"]
        #expect(AgentStep.latest(in: [tool("t", "Agent", input, .running, inner: [inner])], limit: 1).first?.title
            == "Map the code: Read Inner.swift")
        #expect(AgentStep.latest(in: [tool("t", "Agent", input, inner: [inner])], limit: 1).first?.title == "Map the code")
    }
}
