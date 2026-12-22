//
//  FocusTimer.swift
//  NotchOps
//
//  Focus and break countdown
//

import Combine
import Foundation

@MainActor
final class FocusTimer: ObservableObject {
    enum Mode: String, CaseIterable {
        case focus = "Focus"
        case rest = "Break"
    }

    static let shared = FocusTimer()
    static let noticeId = Notice.ownPrefix + "timer"
    static let range = 1...120

    @Published private(set) var mode: Mode = .focus
    @Published private(set) var endsAt: Date?
    @Published private var paused: TimeInterval?
    @Published private var minutes: [Mode: Int]

    private let defaults: UserDefaults
    private let notices: NoticeCenter
    private var alarm: Timer?

    init(defaults: UserDefaults = .standard, notices: NoticeCenter? = nil) {
        self.defaults = defaults
        self.notices = notices ?? .shared
        func saved(_ mode: Mode, _ fallback: Int) -> Int {
            let value = defaults.integer(forKey: "timer.\(mode.rawValue)")
            return Self.range.contains(value) ? value : fallback
        }
        minutes = [.focus: saved(.focus, 25), .rest: saved(.rest, 5)]
    }

    var isRunning: Bool { endsAt != nil }
    /// The length can only change before starting
    var isFresh: Bool { endsAt == nil && paused == nil }

    func remaining(now: Date = Date()) -> TimeInterval {
        if let endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        return paused ?? TimeInterval((minutes[mode] ?? 25) * 60)
    }

    static func text(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    func select(_ mode: Mode) {
        guard mode != self.mode else { return }
        reset()
        self.mode = mode
    }

    func adjust(by amount: Int) {
        guard isFresh, let current = minutes[mode] else { return }
        let value = min(max(current + amount, Self.range.lowerBound), Self.range.upperBound)
        minutes[mode] = value
        defaults.set(value, forKey: "timer.\(mode.rawValue)")
    }

    func start(now: Date = Date()) {
        guard endsAt == nil else { return }
        notices.clear(Self.noticeId)
        let end = now.addingTimeInterval(remaining(now: now))
        paused = nil
        endsAt = end
        alarm = Timer.scheduledTimer(withTimeInterval: end.timeIntervalSince(now), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
    }

    func pause(now: Date = Date()) {
        guard endsAt != nil else { return }
        paused = remaining(now: now)
        stopClock()
    }

    func reset() {
        paused = nil
        stopClock()
    }

    func finish() {
        guard endsAt != nil else { return }
        reset()
        notices.post(Notice(id: Self.noticeId, title: "\(mode.rawValue) finished", level: .info))
        mode = mode == .focus ? .rest : .focus
    }

    private func stopClock() {
        alarm?.invalidate()
        alarm = nil
        endsAt = nil
    }
}
