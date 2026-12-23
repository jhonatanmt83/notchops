//
//  WidgetViews.swift
//  NotchOps
//
//  Widgets shown inside a tab
//

import SwiftUI

struct BoardView: View {
    let widgets: [Widget]
    let onCustomize: () -> Void

    var body: some View {
        if widgets.isEmpty {
            VStack(spacing: 8) {
                Text("This tab is empty")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.4))
                WidgetButton(title: "Add widgets", action: onCustomize)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(alignment: .top, spacing: 0) {
                ForEach(widgets) { widget in
                    if widget != widgets.first {
                        Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1).padding(.vertical, 8)
                    }
                    content(widget)
                        .padding(.horizontal, 12)
                        .frame(minWidth: widget.width, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func content(_ widget: Widget) -> some View {
        switch widget {
        case .aws: AwsWidget()
        case .system: SystemWidget()
        case .limits: LimitsWidget()
        case .calendar: CalendarWidget()
        case .timer: TimerWidget()
        case .todos: TodoWidget()
        case .tray: TrayWidget()
        case .clipboard: ClipboardWidget()
        }
    }
}

struct WidgetTitle: View {
    let text: String
    var detail: String? = nil

    var body: some View {
        HStack {
            Text(text)
            Spacer(minLength: 4)
            if let detail { Text(detail) }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundColor(.white.opacity(0.45))
    }
}

struct WidgetButton: View {
    let title: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isOn ? TerminalColors.amber : .white.opacity(0.75))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(isOn ? TerminalColors.amber.opacity(0.2) : Color.white.opacity(0.1)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - AWS

private struct AwsWidget: View {
    @ObservedObject private var center = NoticeCenter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetTitle(text: "AWS session")
            if let session = center.aws {
                Text(session.remainingText(now: center.now))
                    .font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .foregroundColor(session.color(now: center.now))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text("\(session.expiresAt > center.now ? "Ends" : "Ended") \(session.expiresAt.formatted(.dateTime.weekday().hour().minute()))")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.45))
            } else {
                Text("No login found")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.4))
            }
        }
    }
}

// MARK: - System

private struct SystemWidget: View {
    @StateObject private var stats = SystemStats()

    var body: some View {
        HStack(spacing: 8) {
            Gauge(title: "CPU", value: stats.cpu, color: TerminalColors.green)
            Gauge(title: "RAM", value: stats.memory?.share, color: TerminalColors.blue)
                .help(stats.memory.map {
                    "\($0.used.formatted(.byteCount(style: .memory))) of \($0.total.formatted(.byteCount(style: .memory)))"
                } ?? "")
        }
        .frame(maxWidth: .infinity)
        // Only runs while the widget is on screen
        .task {
            stats.refresh()
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                stats.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

// MARK: - Claude limits

private struct LimitsWidget: View {
    @ObservedObject private var limits = ClaudeLimits.shared
    @State private var now = Date()

    var body: some View {
        Group {
            if limits.session == nil, limits.week == nil {
                VStack(alignment: .leading, spacing: 8) {
                    WidgetTitle(text: "Claude limits")
                    Text("Waiting for data from the status line")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.4))
                }
            } else {
                HStack(spacing: 8) {
                    gauge("5h", limits.session, resetFormat: .dateTime.hour().minute())
                    gauge("Week", limits.week, resetFormat: .dateTime.weekday().hour())
                }
                .frame(maxWidth: .infinity)
            }
        }
        .task {
            while !Task.isCancelled {
                limits.refresh()
                now = Date()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func gauge(_ title: String, _ window: UsageWindow?, resetFormat: Date.FormatStyle) -> some View {
        let window = window?.current(now: now)
        let used = window?.used ?? 0
        let isActive = window.map { $0.resetsAt > now } ?? false
        return Gauge(
            title: title, value: window?.used,
            color: used >= 0.9 ? TerminalColors.red : used >= 0.7 ? TerminalColors.amber : TerminalColors.prompt,
            caption: isActive ? window?.resetsAt.formatted(resetFormat) : nil
        )
        .help(isActive ? "Resets \(window?.resetsAt.formatted(date: .abbreviated, time: .shortened) ?? "")" : "")
    }
}

/// Column filled from the bottom
private struct Gauge: View {
    let title: String
    let value: Double?
    let color: Color
    var caption: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 1) {
                Text(title).foregroundColor(.white.opacity(0.5))
                Text(value.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundColor(color)
            }
            GeometryReader { area in
                Rectangle()
                    .fill(color.opacity(0.25))
                    .overlay(alignment: .top) { color.frame(height: 1.5) }
                    .frame(height: max(1.5, area.size.height * min(1, value ?? 0)))
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .animation(.smooth, value: value)
            if let caption {
                Text(caption).foregroundColor(.white.opacity(0.5)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .font(.system(size: 10, weight: .medium))
        .padding(8)
        .frame(width: 63)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Timer

private struct TimerWidget: View {
    @ObservedObject private var timer = FocusTimer.shared

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(FocusTimer.Mode.allCases, id: \.self) { mode in
                    WidgetButton(title: mode.rawValue, isOn: timer.mode == mode) { timer.select(mode) }
                }
            }

            HStack(spacing: 10) {
                if timer.isFresh { step(-5, symbol: "minus", label: "5 minutes less") }
                TimelineView(.periodic(from: .now, by: timer.isRunning ? 1 : 3600)) { context in
                    Text(FocusTimer.text(timer.remaining(now: context.date)))
                        .font(.system(size: 30, weight: .semibold).monospacedDigit())
                        .foregroundColor(TerminalColors.amber)
                        .fixedSize()
                }
                if timer.isFresh { step(5, symbol: "plus", label: "5 minutes more") }
            }
            .frame(height: 36)

            HStack(spacing: 6) {
                if timer.isRunning {
                    WidgetButton(title: "Pause") { timer.pause() }
                } else {
                    WidgetButton(title: timer.isFresh ? "Start" : "Resume", isOn: true) { timer.start() }
                }
                if !timer.isFresh { WidgetButton(title: "Reset") { timer.reset() } }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func step(_ amount: Int, symbol: String, label: String) -> some View {
        Button { timer.adjust(by: amount) } label: {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.7))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - To-dos

private struct TodoWidget: View {
    @ObservedObject private var store = TodoStore.shared
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetTitle(text: "To-dos", detail: "\(store.pendingCount)")

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(store.items) { item in
                        TodoRow(item: item, onToggle: { store.toggle(item.id) }, onRemove: { store.remove(item.id) })
                    }
                }
            }
            .frame(maxHeight: .infinity)

            TextField("", text: $draft, prompt: Text("Add a task").foregroundColor(.white.opacity(0.4)))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .onSubmit {
                    store.add(draft)
                    draft = ""
                }
        }
    }

    private struct TodoRow: View {
        let item: Todo
        let onToggle: () -> Void
        let onRemove: () -> Void
        @State private var isHovered = false

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button(action: onToggle) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(TerminalColors.amber)
                        Text(item.text)
                            .strikethrough(item.isDone)
                            .foregroundColor(.white.opacity(item.isDone ? 0.35 : 0.9))
                            .lineLimit(2)
                    }
                    .font(.system(size: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
                Button(action: onRemove) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.4))
                }
                .buttonStyle(.plain)
                .opacity(isHovered ? 1 : 0)
                .accessibilityLabel("Delete")
            }
            .onHover { isHovered = $0 }
        }
    }
}
