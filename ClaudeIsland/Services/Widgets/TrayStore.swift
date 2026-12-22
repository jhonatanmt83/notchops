//
//  TrayStore.swift
//  NotchOps
//
//  Files kept at hand in the notch. It only remembers where they are: the
//  originals are never copied, moved or deleted.
//

import Combine
import Foundation

struct TrayItem: Identifiable, Equatable, Codable {
    var id = UUID()
    fileprivate(set) var url: URL
    /// Finds the file again after it is renamed or moved
    fileprivate var bookmark: Data?
    fileprivate(set) var isMissing = false

    var name: String { url.lastPathComponent }
}

@MainActor
final class TrayStore: ObservableObject {
    static let shared = TrayStore()

    @Published private(set) var items: [TrayItem] {
        didSet { defaults.set(try? JSONEncoder().encode(items), forKey: Self.key) }
    }
    /// A file is being dragged over the panel
    @Published var isTargeted = false

    private static let key = "tray"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([TrayItem].self, from: $0) } ?? []
    }

    /// Files that can be opened, dragged or sent now
    var available: [URL] { items.filter { !$0.isMissing }.map(\.url) }

    func add(_ urls: [URL]) {
        for url in urls.map(\.standardizedFileURL) where url.isFileURL && !items.contains(where: { $0.url == url }) {
            items.append(TrayItem(url: url, bookmark: try? url.bookmarkData()))
        }
    }

    func remove(_ id: TrayItem.ID) { items.removeAll { $0.id == id } }
    func clear() { items = [] }

    /// Files may have changed while the tray was not on screen
    func refresh() {
        let current = items.map { item in
            var item = item
            var isStale = false
            if let bookmark = item.bookmark,
               let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &isStale) {
                item.url = url.standardizedFileURL
                if isStale, let renewed = try? url.bookmarkData() { item.bookmark = renewed }
            }
            item.isMissing = !FileManager.default.fileExists(atPath: item.url.path)
            return item
        }
        if current != items { items = current }
    }
}
