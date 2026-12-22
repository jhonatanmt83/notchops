//
//  TurnState.swift
//  NotchOps
//
//  Reads from the transcript whether the current turn is over.
//

import Foundation

/// What the end of a session transcript says about the current turn.
nonisolated enum TurnState: Equatable, Sendable {
    /// The last relevant entry closes the turn
    case finished(at: Date)
    /// The last relevant entry is part of a turn in progress
    case active
    /// No transcript, or nothing relevant in it
    case unknown

    /// Claude Code writes the user entry shortly after the prompt hook fires, and
    /// hooks may still be in flight right after a turn ends.
    static let settleTime: TimeInterval = 3

    /// A prompt missing from the transcript after this long never started a turn,
    /// for example because another hook blocked it.
    static let promptTimeout: TimeInterval = 30

    /// Silence after which a compaction counts as cancelled.
    static let compactionTimeout: TimeInterval = 300

    /// How much of the transcript tail is read first; doubled until an entry matches.
    private static let initialTail: UInt64 = 64 * 1024
    private static let maximumTail: UInt64 = 8 * 1024 * 1024

    static func shouldCorrect(_ state: TurnState, lastPromptAt: Date?, lastHookAt: Date?, now: Date) -> Bool {
        guard case .finished(let end) = state else { return false }
        // The user already sent a newer prompt that the transcript does not show yet.
        if let lastPromptAt, lastPromptAt > end, now.timeIntervalSince(lastPromptAt) < promptTimeout { return false }
        if let lastHookAt, now.timeIntervalSince(lastHookAt) < settleTime { return false }
        return now.timeIntervalSince(end) >= settleTime
    }

    static func read(path: String) -> TurnState {
        guard let handle = FileHandle(forReadingAtPath: path) else { return .unknown }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return .unknown }

        var tail = initialTail
        while true {
            let offset = size > tail ? size - tail : 0
            guard (try? handle.seek(toOffset: offset)) != nil,
                  let data = try? handle.readToEnd() else { return .unknown }
            let state = evaluate(data, startsMidLine: offset > 0)
            if state != .unknown || offset == 0 || tail >= maximumTail { return state }
            tail *= 2
        }
    }

    static func evaluate(_ data: Data, startsMidLine: Bool = false) -> TurnState {
        var lines = data.split(separator: UInt8(ascii: "\n"))
        if startsMidLine, !lines.isEmpty { lines.removeFirst() }
        for line in lines.reversed() {
            if let state = classify(line) { return state }
        }
        return .unknown
    }

    /// nil for entries that say nothing about the turn (titles, snapshots, attachments).
    private static func classify(_ line: Data) -> TurnState? {
        guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              entry["isSidechain"] as? Bool != true else { return nil }

        switch entry["type"] as? String {
        case "system":
            switch entry["subtype"] as? String {
            case "turn_duration":
                return finished(entry)
            case "stop_hook_summary":
                return finished(entry)
            default:
                return nil
            }
        case "assistant":
            return entry["isApiErrorMessage"] as? Bool == true ? finished(entry) : .active
        case "user":
            if entry["isCompactSummary"] as? Bool == true { return nil }
            let text = firstText(entry)
            if text.hasPrefix("[Request interrupted by user") { return finished(entry) }
            // Local slash commands (/model, /cost) do not start a turn.
            if text.hasPrefix("<local-command") || text.hasPrefix("<command-name>") { return nil }
            return .active
        default:
            return nil
        }
    }

    private static func finished(_ entry: [String: Any]) -> TurnState? {
        guard let text = entry["timestamp"] as? String else { return nil }
        let style = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        guard let date = (try? style.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else { return nil }
        return .finished(at: date)
    }

    private static func firstText(_ entry: [String: Any]) -> String {
        let content = (entry["message"] as? [String: Any])?["content"]
        if let text = content as? String { return text }
        return ((content as? [[String: Any]])?.first?["text"] as? String) ?? ""
    }
}
