//
//  TodoStore.swift
//  NotchOps
//
//  Short to-do list kept on this Mac
//

import Combine
import Foundation

struct Todo: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var isDone = false
}

@MainActor
final class TodoStore: ObservableObject {
    static let shared = TodoStore()

    @Published private(set) var items: [Todo] {
        didSet { defaults.set(try? JSONEncoder().encode(items), forKey: Self.key) }
    }

    private static let key = "todos"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Todo].self, from: $0) } ?? []
    }

    var pendingCount: Int { items.count { !$0.isDone } }

    func add(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        items.append(Todo(text: text))
    }

    func toggle(_ id: Todo.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isDone.toggle()
    }

    func remove(_ id: Todo.ID) { items.removeAll { $0.id == id } }
}
