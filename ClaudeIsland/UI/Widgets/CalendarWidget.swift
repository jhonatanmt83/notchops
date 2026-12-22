//
//  CalendarWidget.swift
//  NotchOps
//
//  Month and the events of one day
//

import SwiftUI

struct CalendarWidget: View {
    @ObservedObject var store: CalendarStore = .shared

    var body: some View {
        // The month only fits when the tab gives the widget enough room
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) {
                MonthGrid(store: store).frame(width: 190)
                DayList(store: store).frame(minWidth: 180, idealWidth: 180, maxWidth: .infinity)
            }
            DayList(store: store)
        }
        .onAppear { store.select(Date()) }
    }
}

private struct ArrowButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(0.6))
                .frame(width: 20, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct MonthGrid: View {
    @ObservedObject var store: CalendarStore
    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                Text(store.day.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                ArrowButton(symbol: "chevron.left", label: "Previous month") { store.moveMonth(by: -1) }
                ArrowButton(symbol: "chevron.right", label: "Next month") { store.moveMonth(by: 1) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 1) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, name in
                    Text(name).font(.system(size: 9, weight: .medium)).foregroundColor(.white.opacity(0.35))
                }
                ForEach(Array(CalendarStore.grid(for: store.day, calendar: calendar).enumerated()), id: \.offset) { _, day in
                    if let day { cell(day) } else { Color.clear.frame(height: 23) }
                }
            }
        }
    }

    private var weekdays: [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(names[first...] + names[..<first])
    }

    private func cell(_ day: Date) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: store.day)
        let isToday = calendar.isDateInToday(day)
        return Button { store.select(day) } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.system(size: 11, weight: isToday ? .bold : .regular).monospacedDigit())
                .foregroundColor(isToday ? TerminalColors.amber : .white.opacity(0.8))
                .frame(width: 23, height: 23)
                .background(Circle().fill(Color.white.opacity(isSelected ? 0.16 : 0)))
                .overlay(alignment: .bottom) {
                    if store.hasEvents(on: day) {
                        Circle().fill(Color.white.opacity(0.5)).frame(width: 3, height: 3).offset(y: -1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct DayList: View {
    @ObservedObject var store: CalendarStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text(Calendar.current.isDateInToday(store.day)
                     ? "Today" : store.day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                Spacer()
                ArrowButton(symbol: "chevron.left", label: "Previous day") { store.moveDay(by: -1) }
                ArrowButton(symbol: "chevron.right", label: "Next day") { store.moveDay(by: 1) }
            }
            content
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch store.access {
        case .unknown:
            message("NotchOps needs permission to show your events.")
            WidgetButton(title: "Allow access", isOn: true) { store.requestAccess() }
        case .denied:
            message("Calendar access is off.")
            WidgetButton(title: "Open Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            }
        case .granted where store.dayEvents.isEmpty:
            message("No events")
        case .granted:
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(store.dayEvents) { event in row(event) }
                }
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundColor(.white.opacity(0.4))
    }

    private func row(_ event: CalendarEvent) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Capsule().fill(event.color.map { Color(cgColor: $0) } ?? TerminalColors.blue).frame(width: 3, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.9)).lineLimit(1)
                Text(event.isAllDay ? "All day" : (event.start..<event.end).formatted(.interval.hour().minute()))
                    .font(.system(size: 11)).foregroundColor(.white.opacity(0.45))
            }
        }
        .opacity(event.end < Date() ? 0.5 : 1)
    }
}
