import Foundation
import Testing
@testable import NotchOps

private let end = "2026-01-01T10:00:00.000Z"
private let endDate = Date(timeIntervalSince1970: 1_767_261_600)
private let prompt = #"{"type":"user","timestamp":"2026-01-01T09:59:00.000Z","message":{"content":"hi"}}"#
private let reply = #"{"type":"assistant","message":{"stop_reason":"end_turn","content":[]}}"#
private let done = #"{"type":"system","subtype":"turn_duration","timestamp":"\#(end)"}"#

private func evaluate(_ lines: String...) -> TurnState {
    TurnState.evaluate(Data(lines.joined(separator: "\n").utf8))
}

@Suite struct TurnStateTests {
    @Test func turnDurationFinishesTheTurn() {
        #expect(evaluate(prompt, reply, done) == .finished(at: endDate))
    }

    @Test func bookkeepingAfterTheEndIsIgnored() {
        #expect(evaluate(done, #"{"type":"attachment"}"#, #"{"type":"system","subtype":"away_summary"}"#,
                         #"{"type":"user","message":{"content":"<command-name>/model"}}"#) == .finished(at: endDate))
    }

    @Test func aReplyWithoutAnEndMarkerIsStillActive() {
        #expect(evaluate(done, prompt, reply) == .active)
    }

    @Test func stopHookThatContinuesTheTurnIsActive() {
        let stop = #"{"type":"system","subtype":"stop_hook_summary","timestamp":"\#(end)"}"#
        #expect(evaluate(reply, stop) == .finished(at: endDate))
        #expect(evaluate(reply, stop, #"{"type":"user","isMeta":true,"message":{"content":"keep going"}}"#) == .active)
    }

    @Test func interruptFinishesTheTurn() {
        #expect(evaluate(reply, #"{"type":"user","timestamp":"\#(end)","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#) == .finished(at: endDate))
    }

    @Test func subagentEntriesAndBrokenLinesAreIgnored() {
        #expect(evaluate(done, #"{"type":"assistant","isSidechain":true,"message":{}}"#, "{broken") == .finished(at: endDate))
        #expect(evaluate("{broken") == .unknown)
    }

    @Test func readGrowsTheTailPastHugeEntries() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let huge = #"{"type":"attachment","x":""# + String(repeating: "é", count: 200_000) + #""}"#
        try [prompt, done, huge].joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        #expect(TurnState.read(path: url.path) == .finished(at: endDate))
        #expect(TurnState.read(path: "/nonexistent") == .unknown)
    }

    @Test func correctionWaitsForNewerPromptsAndRecentHooks() {
        let state = TurnState.finished(at: endDate)
        let later = endDate.addingTimeInterval(60)
        #expect(TurnState.shouldCorrect(state, lastPromptAt: endDate - 60, lastHookAt: endDate, now: later))
        #expect(TurnState.shouldCorrect(state, lastPromptAt: nil, lastHookAt: nil, now: later))
        #expect(!TurnState.shouldCorrect(state, lastPromptAt: endDate + 40, lastHookAt: endDate, now: later))
        // A prompt that never reached the transcript (blocked by a hook) must not disable the check forever.
        #expect(TurnState.shouldCorrect(state, lastPromptAt: endDate + 10, lastHookAt: endDate + 10, now: endDate + 41))
        #expect(!TurnState.shouldCorrect(state, lastPromptAt: nil, lastHookAt: later - 1, now: later))
        #expect(!TurnState.shouldCorrect(.active, lastPromptAt: nil, lastHookAt: nil, now: later))
    }
}
