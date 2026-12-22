//
//  CalendarStore.swift
//  NotchOps
//
//  Events from the macOS Calendar app
//

import Combine
import EventKit
import Foundation

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: CGColor?

    /// Whether any part of the event falls on that day
    func occurs(on day: Date, calendar: Calendar) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        return start < dayEnd && (end > dayStart || start >= dayStart)
    }
}

@MainActor
final class CalendarStore: ObservableObject {
    enum Access { case unknown, granted, denied }

    static let shared = CalendarStore()

    @Published private(set) var access: Access = .unknown
    @Published private(set) var events: [CalendarEvent] = []
    @Published private(set) var day: Date

    private let calendar: Calendar
    private let store = EKEventStore()
    private var changes: AnyCancellable?

    init(calendar: Calendar = .current, today: Date = Date()) {
        self.calendar = calendar
        day = calendar.startOfDay(for: today)
        changes = NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.reload() } }
    }

    var dayEvents: [CalendarEvent] {
        events.filter { $0.occurs(on: day, calendar: calendar) }
            .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
    }

    func hasEvents(on day: Date) -> Bool { events.contains { $0.occurs(on: day, calendar: calendar) } }

    func requestAccess() {
        Task {
            _ = try? await store.requestFullAccessToEvents()
            store.reset()
            reload()
        }
    }

    func select(_ day: Date) {
        self.day = calendar.startOfDay(for: day)
        reload()
    }

    func moveDay(by amount: Int) { calendar.date(byAdding: .day, value: amount, to: day).map(select) }
    func moveMonth(by amount: Int) { calendar.date(byAdding: .month, value: amount, to: day).map(select) }

    /// Loads the month of the selected day
    func reload() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted
        case .notDetermined: access = .unknown
        default: access = .denied
        }
        guard access == .granted, let month = calendar.dateInterval(of: .month, for: day) else {
            events = []
            return
        }
        let found = store.events(matching: store.predicateForEvents(withStart: month.start, end: month.end, calendars: nil))
        let loaded = found.map {
            CalendarEvent(
                id: "\($0.eventIdentifier ?? "")-\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "",
                start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay, color: $0.calendar?.cgColor
            )
        }
        if loaded != events { events = loaded }
    }

    /// Days of the month in rows of seven, nil where the week belongs to another month
    static func grid(for day: Date, calendar: Calendar) -> [Date?] {
        guard let month = calendar.dateInterval(of: .month, for: day),
              let count = calendar.range(of: .day, in: .month, for: day)?.count else { return [] }
        let offset = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset)
            + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month.start) }
    }
}
