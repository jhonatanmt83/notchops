//
//  QuestionBar.swift
//  NotchOps
//
//  Answers AskUserQuestion from the notch.
//

import SwiftUI

struct QuestionBar: View {
    let questions: [PendingQuestion]
    let onSubmit: ([String: String]) -> Void

    @State private var selected: [String: Set<String>] = [:]
    @State private var custom: [String: String] = [:]

    /// nil until every question has an answer
    private var answers: [String: String]? {
        var result: [String: String] = [:]
        for question in questions {
            guard let answer = question.answer(
                selected: selected[question.id] ?? [],
                custom: custom[question.id] ?? ""
            ) else { return nil }
            result[question.text] = answer
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(questions) { question in
                        section(question)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 240)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("You can also answer in the terminal")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.4))
                Spacer()
                Button {
                    if let answers { onSubmit(answers) }
                } label: {
                    Text("Send")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(answers == nil ? .white.opacity(0.4) : .black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(answers == nil ? 0.1 : 0.95))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(answers == nil)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.2))
    }

    private func section(_ question: PendingQuestion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(question.text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(TerminalColors.amber)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(question.options, id: \.label) { option in
                optionRow(option, in: question)
            }

            TextField("Other answer", text: Binding(
                get: { custom[question.id] ?? "" },
                set: { custom[question.id] = $0 }
            ), prompt: Text("Other answer").foregroundColor(.white.opacity(0.4)))
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
        }
    }

    private func optionRow(_ option: PendingQuestion.Option, in question: PendingQuestion) -> some View {
        let isSelected = selected[question.id]?.contains(option.label) == true
        return Button {
            toggle(option.label, in: question)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: icon(isSelected: isSelected, multiSelect: question.multiSelect))
                    .font(.system(size: 11))
                    .foregroundColor(isSelected ? TerminalColors.green : .white.opacity(0.4))
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.label)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                    if let detail = option.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(isSelected ? 0.12 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func icon(isSelected: Bool, multiSelect: Bool) -> String {
        if multiSelect { return isSelected ? "checkmark.square.fill" : "square" }
        return isSelected ? "largecircle.fill.circle" : "circle"
    }

    private func toggle(_ label: String, in question: PendingQuestion) {
        var labels = selected[question.id] ?? []
        if question.multiSelect {
            labels.formSymmetricDifference([label])
        } else {
            labels = [label]
            custom[question.id] = ""
        }
        selected[question.id] = labels
    }
}
