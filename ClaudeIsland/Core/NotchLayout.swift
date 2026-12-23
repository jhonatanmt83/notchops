//
//  NotchLayout.swift
//  NotchOps
//
//  Tabs of the opened notch and the widgets inside them
//

import Combine
import Foundation

enum Widget: String, CaseIterable, Identifiable {
    case aws, system, limits, timer, todos, calendar, tray, clipboard

    var id: String { rawValue }

    var name: String {
        switch self {
        case .aws: return "AWS"
        case .system: return "CPU and RAM"
        case .limits: return "Claude"
        case .calendar: return "Calendar"
        case .timer: return "Timer"
        case .todos: return "To-dos"
        case .tray: return "Tray"
        case .clipboard: return "Clipboard"
        }
    }

    var width: CGFloat {
        switch self {
        case .aws: return 120
        case .system, .limits: return 158
        case .calendar: return 210
        case .timer: return 190
        case .todos: return 210
        case .tray, .clipboard: return 260
        }
    }
}

struct NotchTab: Identifiable, Equatable, Codable {
    static let agentsId = "agents"
    static let alertsId = "alerts"
    static let symbols = [
        "house", "star", "calendar", "bolt", "timer", "checklist", "cloud", "server.rack",
        "cart", "shippingbox", "tray", "chart.bar", "wrench.and.screwdriver",
    ]

    let id: String
    var name: String
    var symbol: String
    var widgets: [Widget] = []
    var isHidden = false

    /// Agents and Alerts have their own content; every other tab holds widgets
    var isBoard: Bool { id != Self.agentsId && id != Self.alertsId }

    init(id: String = UUID().uuidString, name: String, symbol: String, widgets: [Widget] = []) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.widgets = widgets
    }

    private enum CodingKeys: String, CodingKey { case id, name, symbol, widgets, isHidden }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        symbol = try values.decode(String.self, forKey: .symbol)
        isHidden = try values.decode(Bool.self, forKey: .isHidden)
        // Skip widgets this version does not know instead of losing the layout
        widgets = try values.decode([String].self, forKey: .widgets).compactMap(Widget.init(rawValue:))
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(symbol, forKey: .symbol)
        try values.encode(isHidden, forKey: .isHidden)
        try values.encode(widgets.map(\.rawValue), forKey: .widgets)
    }
}

@MainActor
final class NotchLayout: ObservableObject {
    static let shared = NotchLayout()

    @Published private(set) var tabs: [NotchTab] {
        didSet { defaults.set(try? JSONEncoder().encode(tabs), forKey: Self.key) }
    }

    private static let key = "layout.tabs"
    private static let versionKey = "layout.version"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var tabs = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([NotchTab].self, from: $0) }
            ?? [NotchTab(id: "home", name: "Home", symbol: "house", widgets: [.aws, .system, .timer, .todos])]
        // Widgets added after the first version reach saved layouts once
        let version = defaults.integer(forKey: Self.versionKey)
        if version < 2, let home = tabs.firstIndex(where: { $0.id == "home" }) {
            if !tabs[home].widgets.contains(.limits) {
                let place = tabs[home].widgets.firstIndex(of: .system).map { $0 + 1 } ?? tabs[home].widgets.endIndex
                tabs[home].widgets.insert(.limits, at: place)
            }
            tabs.insert(NotchTab(id: "calendar", name: "Calendar", symbol: "calendar", widgets: [.calendar]), at: home + 1)
        }
        if version < 3 {
            let place = tabs.firstIndex { $0.id == "calendar" }.map { $0 + 1 } ?? tabs.endIndex
            tabs.insert(NotchTab(id: "tray", name: "Tray", symbol: "tray", widgets: [.tray]), at: place)
        }
        if version < 4, let tray = tabs.firstIndex(where: { $0.id == "tray" }), !tabs[tray].widgets.contains(.clipboard) {
            tabs[tray].widgets.append(.clipboard)
        }
        if !tabs.contains(where: { $0.id == NotchTab.agentsId }) {
            tabs.append(NotchTab(id: NotchTab.agentsId, name: "Agents", symbol: "sparkles"))
        }
        if !tabs.contains(where: { $0.id == NotchTab.alertsId }) {
            tabs.append(NotchTab(id: NotchTab.alertsId, name: "Alerts", symbol: "bell"))
        }
        self.tabs = tabs
        if version < 4 {
            defaults.set(4, forKey: Self.versionKey)
            defaults.set(try? JSONEncoder().encode(tabs), forKey: Self.key)
        }
    }

    var visibleTabs: [NotchTab] { tabs.filter { !$0.isHidden } }
    var showsAlertsTab: Bool { visibleTabs.contains { $0.id == NotchTab.alertsId } }

    /// Where dropped files go; nil when no visible tab has the tray
    var trayTab: String? { visibleTabs.first { $0.isBoard && $0.widgets.contains(.tray) }?.id }

    func tab(_ id: String) -> NotchTab? { tabs.first { $0.id == id } }

    /// The tab itself, or the first visible one when it is hidden or deleted
    func resolve(_ id: String?) -> String {
        visibleTabs.first { $0.id == id }?.id ?? visibleTabs.first?.id ?? NotchTab.agentsId
    }

    @discardableResult
    func addTab() -> NotchTab {
        let tab = NotchTab(name: "New tab", symbol: "star")
        tabs.append(tab)
        return tab
    }

    func remove(_ id: String) {
        tabs.removeAll { $0.id == id && $0.isBoard }
    }

    func move(_ id: String, by offset: Int) {
        guard let from = tabs.firstIndex(where: { $0.id == id }), tabs.indices.contains(from + offset) else { return }
        tabs.swapAt(from, from + offset)
    }

    /// Agents always stays visible: approvals and questions are answered there.
    func toggleHidden(_ id: String) {
        guard id != NotchTab.agentsId else { return }
        update(id) { $0.isHidden.toggle() }
    }

    func rename(_ id: String, to name: String) { update(id) { $0.name = String(name.prefix(20)) } }
    func setSymbol(_ id: String, to symbol: String) { update(id) { $0.symbol = symbol } }

    /// Turning a widget on adds it at the end, so the order is the order of choice.
    func toggle(_ widget: Widget, in id: String) {
        update(id) { tab in
            guard tab.isBoard else { return }
            if tab.widgets.contains(widget) {
                tab.widgets.removeAll { $0 == widget }
            } else {
                tab.widgets.append(widget)
            }
        }
    }

    private func update(_ id: String, _ change: (inout NotchTab) -> Void) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        change(&tabs[index])
    }
}
