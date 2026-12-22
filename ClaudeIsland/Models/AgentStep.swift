//
//  AgentStep.swift
//  NotchOps
//
//  One line of what an agent did or is doing in the current turn
//

import Foundation

struct AgentStep: Identifiable, Equatable {
    let id: String
    let title: String
    let status: ToolStatus
    var added = 0
    var removed = 0

    /// The last steps since the user's last message, oldest first
    static func latest(in items: [ChatHistoryItem], limit: Int) -> [AgentStep] {
        var steps: [AgentStep] = []
        for item in items.reversed() {
            if case .user = item.type { break }
            guard case .toolCall(let tool) = item.type else { continue }
            steps.append(AgentStep(id: item.id, tool: tool))
            if steps.count == limit { break }
        }
        return steps.reversed()
    }

    private init(id: String, tool: ToolCallItem) {
        self.id = id
        status = tool.status
        var title = Self.title(tool.name, tool.input)
        if tool.isSubagentContainer, tool.status == .running, let inner = tool.subagentTools.last {
            title += ": " + Self.title(inner.name, inner.input)
        }
        self.title = title
        if case .edit(let edit) = tool.structuredResult {
            let lines = (edit.structuredPatch ?? []).flatMap(\.lines)
            added = lines.count { $0.hasPrefix("+") }
            removed = lines.count { $0.hasPrefix("-") }
        }
    }

    private static func title(_ name: String, _ input: [String: String]) -> String {
        func with(_ verb: String, _ detail: String?) -> String {
            // Only the first line fits, and commands can be very long
            let line = detail?.split(whereSeparator: \.isNewline).first.map { String($0.prefix(120)) }
            return [verb, line].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        }
        let file = (input["file_path"] ?? input["notebook_path"]).map { ($0 as NSString).lastPathComponent }
        switch name {
        case "Bash":
            return input["description"].flatMap { $0.isEmpty ? nil : with("", $0) } ?? with("Run", input["command"])
        case "Read", "Edit", "Write": return with(name, file)
        case "NotebookEdit": return with("Edit", file)
        case "Grep", "Glob": return with("Search", input["pattern"])
        case "WebSearch", "ToolSearch": return with("Search", input["query"])
        case "WebFetch": return with("Fetch", input["url"].flatMap { URL(string: $0)?.host() })
        case "Skill": return with("Skill", input["skill"])
        case "Task", "Agent": return input["description"].flatMap { $0.isEmpty ? nil : with("", $0) } ?? "Agent"
        case "TodoWrite": return "Update plan"
        default: return MCPToolFormatter.formatToolName(name)
        }
    }
}
