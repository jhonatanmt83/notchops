//
//  PendingQuestion.swift
//  NotchOps
//
//  A question Claude asks through the AskUserQuestion tool.
//

import Foundation

nonisolated struct PendingQuestion: Equatable, Identifiable, Sendable {
    struct Option: Equatable, Sendable {
        let label: String
        let detail: String?
    }

    let text: String
    let options: [Option]
    let multiSelect: Bool

    var id: String { text }

    /// Empty when the input has no usable question; the terminal still shows it.
    static func parse(_ toolInput: [String: AnyCodable]?) -> [PendingQuestion] {
        guard let raw = toolInput?["questions"]?.value as? [Any] else { return [] }
        let questions = raw.compactMap { item -> PendingQuestion? in
            guard let question = item as? [String: Any],
                  let text = question["question"] as? String else { return nil }
            let options = (question["options"] as? [Any] ?? []).compactMap { item -> Option? in
                guard let option = item as? [String: Any],
                      let label = option["label"] as? String else { return nil }
                return Option(label: label, detail: option["description"] as? String)
            }
            return PendingQuestion(text: text, options: options, multiSelect: question["multiSelect"] as? Bool ?? false)
        }
        // A partial answer would silently drop a question.
        return questions.count == raw.count ? questions : []
    }

    /// Claude Code expects multi-select labels joined by commas, in option order.
    func answer(selected: Set<String>, custom: String) -> String? {
        let typed = custom.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts = options.map(\.label).filter(selected.contains)
        if !typed.isEmpty {
            parts = multiSelect ? parts + [typed] : [typed]
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
