//
//  ClaudeLimits.swift
//  NotchOps
//
//  Claude plan usage: 5-hour session and week
//

import Combine
import Darwin
import Foundation

struct UsageWindow: Equatable {
    /// 0...1
    let used: Double
    let resetsAt: Date

    /// A window that already reset starts again from zero
    func current(now: Date) -> UsageWindow {
        resetsAt > now ? self : UsageWindow(used: 0, resetsAt: resetsAt)
    }

    /// Every open session reports what it last heard, so an idle one can bring
    /// old numbers. Usage only grows until the window resets.
    static func newest(_ old: UsageWindow?, _ new: UsageWindow?) -> UsageWindow? {
        guard let old, let new else { return new ?? old }
        if old.resetsAt == new.resetsAt { return old.used > new.used ? old : new }
        return old.resetsAt > new.resetsAt ? old : new
    }
}

/// Reads the JSON that Claude Code gives to the status line command. The user's
/// status line script has to save it to `file`; see the README.
@MainActor
final class ClaudeLimits: ObservableObject {
    static let shared = ClaudeLimits()

    @Published private(set) var session: UsageWindow?
    @Published private(set) var week: UsageWindow?

    private let file: URL

    init(file: URL? = nil) {
        self.file = file ?? URL(fileURLWithPath: "/tmp/claude-usage-data-\(getuid()).json")
    }

    private struct Status: Decodable {
        struct Limits: Decodable {
            struct Window: Decodable {
                let used_percentage: Double
                let resets_at: Double

                var usage: UsageWindow {
                    UsageWindow(used: min(max(used_percentage / 100, 0), 1), resetsAt: Date(timeIntervalSince1970: resets_at))
                }
            }
            let five_hour: Window?
            let seven_day: Window?
        }
        let rate_limits: Limits?
    }

    func refresh() {
        // Sessions that have not talked to Claude yet send no limits: keep the last ones
        guard let data = try? Data(contentsOf: file),
              let limits = (try? JSONDecoder().decode(Status.self, from: data))?.rate_limits else { return }
        let newSession = UsageWindow.newest(session, limits.five_hour?.usage)
        let newWeek = UsageWindow.newest(week, limits.seven_day?.usage)
        if newSession != session { session = newSession }
        if newWeek != week { week = newWeek }
    }
}
