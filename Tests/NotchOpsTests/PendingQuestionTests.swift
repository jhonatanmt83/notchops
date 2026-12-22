import Foundation
import Testing
@testable import NotchOps

private func parse(_ json: String) throws -> [PendingQuestion] {
    PendingQuestion.parse(try JSONDecoder().decode([String: AnyCodable].self, from: Data(json.utf8)))
}

@Suite struct PendingQuestionTests {
    @Test func parsesAndAnswers() throws {
        let question = try #require(try parse(#"{"questions":[{"question":"Which?","multiSelect":true,"options":[{"label":"A","description":"first"},{"label":"B"}]}]}"#).first)
        #expect(question.options.map(\.label) == ["A", "B"])
        #expect(question.answer(selected: ["B", "A"], custom: "") == "A, B")
        #expect(question.answer(selected: ["A"], custom: " C ") == "A, C")
        #expect(question.answer(selected: [], custom: "  ") == nil)
    }

    @Test func typedAnswerReplacesASingleChoice() throws {
        let question = try #require(try parse(#"{"questions":[{"question":"Which?","options":[{"label":"A"}]}]}"#).first)
        #expect(question.answer(selected: ["A"], custom: "other") == "other")
    }

    @Test func incompleteInputFallsBackToTheTerminal() throws {
        #expect(try parse(#"{"questions":[{"question":"ok"},{"header":"no text"}]}"#).isEmpty)
        #expect(try parse("{}").isEmpty)
    }
}
