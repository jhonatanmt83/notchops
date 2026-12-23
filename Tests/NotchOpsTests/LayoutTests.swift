import Foundation
import Testing
@testable import NotchOps

@MainActor
@Suite struct LayoutTests {
    let defaults = UserDefaults(suiteName: "notchops-tests-\(UUID().uuidString)")!

    private func viewModel(_ layout: NotchLayout) -> NotchViewModel {
        NotchViewModel(
            deviceNotchRect: CGRect(x: 650, y: 0, width: 200, height: 32),
            screenRect: CGRect(x: 0, y: 0, width: 1500, height: 1000),
            windowHeight: 750, hasPhysicalNotch: true, layout: layout
        )
    }

    @Test func customTabsSurviveARestart() {
        let layout = NotchLayout(defaults: defaults)
        #expect(layout.visibleTabs.map(\.name) == ["Home", "Calendar", "Tray", "Agents", "Alerts"])
        let tab = layout.addTab()
        layout.rename(tab.id, to: "Stores")
        layout.setSymbol(tab.id, to: "cart")
        layout.toggle(.todos, in: tab.id)
        layout.toggle(.aws, in: tab.id)
        layout.move(tab.id, by: -1)
        layout.toggleHidden(NotchTab.alertsId)

        let reloaded = NotchLayout(defaults: defaults)
        #expect(reloaded.tabs == layout.tabs)
        #expect(reloaded.visibleTabs.map(\.name) == ["Home", "Calendar", "Tray", "Agents", "Stores"])
        #expect(reloaded.tab(tab.id)?.widgets == [.todos, .aws])
        #expect(reloaded.showsAlertsTab == false)
    }

    @Test func agentsCannotBeHiddenOrDeleted() {
        let layout = NotchLayout(defaults: defaults)
        layout.toggleHidden(NotchTab.agentsId)
        layout.remove(NotchTab.agentsId)
        layout.remove(NotchTab.alertsId)
        layout.remove("home")
        layout.remove("calendar")
        layout.remove("tray")
        #expect(layout.visibleTabs.map(\.id) == [NotchTab.agentsId, NotchTab.alertsId])
        layout.move(NotchTab.agentsId, by: -1)
        #expect(layout.tabs.first?.id == NotchTab.agentsId)
    }

    @Test func unknownWidgetsDoNotLoseTheLayout() {
        let saved = #"[{"id":"x","name":"Mine","symbol":"star","isHidden":false,"widgets":["future","timer"]}]"#
        defaults.set(Data(saved.utf8), forKey: "layout.tabs")
        let layout = NotchLayout(defaults: defaults)
        #expect(layout.tab("x")?.widgets == [.timer])
        #expect(layout.tab(NotchTab.agentsId) != nil)
    }

    @Test func savedLayoutsGetNewWidgetsOnlyOnce() {
        let saved = #"[{"id":"home","name":"Mine","symbol":"star","isHidden":false,"widgets":["system","todos"]}]"#
        defaults.set(Data(saved.utf8), forKey: "layout.tabs")
        let layout = NotchLayout(defaults: defaults)
        #expect(layout.tab("home")?.widgets == [.system, .limits, .todos])
        #expect(layout.tabs.map(\.id).prefix(3) == ["home", "calendar", "tray"])
        layout.remove("calendar")
        layout.toggle(.limits, in: "home")

        let reloaded = NotchLayout(defaults: defaults)
        #expect(reloaded.tab("home")?.widgets == [.system, .todos])
        #expect(reloaded.tab("calendar") == nil)
    }

    @Test func reopensTheLastTabAndRequestsOpenAgents() {
        let layout = NotchLayout(defaults: defaults)
        let model = viewModel(layout)
        #expect(model.selectedTab == "home")
        model.notchOpen(reason: .click)
        model.select(tab: NotchTab.alertsId)
        model.notchClose()
        model.notchOpen(reason: .hover)
        #expect(model.selectedTab == NotchTab.alertsId)
        model.notchClose()

        model.notchOpen(reason: .notification)
        #expect(model.selectedTab == NotchTab.agentsId)
        model.notchClose()
        #expect(model.selectedTab == NotchTab.alertsId)

        layout.toggleHidden(NotchTab.alertsId)
        model.notchOpen(reason: .click)
        model.notchClose()
        #expect(model.selectedTab == "home")
    }
}

@MainActor
@Suite struct WidgetTests {
    let defaults = UserDefaults(suiteName: "notchops-tests-\(UUID().uuidString)")!
    let center = NoticeCenter(
        folder: URL(fileURLWithPath: "/nonexistent/notices"), awsFolder: URL(fileURLWithPath: "/nonexistent/aws")
    )
    let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func timerPausesResumesAndAnnouncesTheEnd() {
        let timer = FocusTimer(defaults: defaults, notices: center)
        timer.adjust(by: -15)
        #expect(FocusTimer.text(timer.remaining()) == "10:00")
        timer.start(now: start)
        #expect(FocusTimer.text(timer.remaining(now: start + 61)) == "08:59")
        timer.adjust(by: 5)
        timer.pause(now: start + 120)
        #expect(FocusTimer.text(timer.remaining(now: start + 999)) == "08:00")
        timer.start(now: start + 1000)
        #expect(FocusTimer.text(timer.remaining(now: start + 1060)) == "07:00")

        timer.finish()
        #expect(center.notices.map(\.title) == ["Focus finished"])
        #expect(timer.mode == .rest && timer.isFresh)
        timer.start()
        #expect(center.notices.isEmpty)
        timer.reset()
        #expect(FocusTimer(defaults: defaults, notices: center).remaining() == 600)
    }

    @Test func timerLengthStaysInRange() {
        let timer = FocusTimer(defaults: defaults, notices: center)
        timer.adjust(by: -500)
        #expect(timer.remaining() == 60)
        timer.adjust(by: 500)
        #expect(timer.remaining() == 120 * 60)
    }

    @Test func ownNoticesCanBeDismissed() {
        center.post(Notice(id: Notice.ownPrefix + "x", title: "x"))
        center.dismiss(center.notices[0])
        center.refresh()
        #expect(center.notices.isEmpty)
    }

    @Test func todosSurviveARestart() {
        let store = TodoStore(defaults: defaults)
        store.add("  Ship it ")
        store.add("   ")
        store.add("Rest")
        store.toggle(store.items[0].id)
        store.remove(store.items[1].id)
        let reloaded = TodoStore(defaults: defaults)
        #expect(reloaded.items.map(\.text) == ["Ship it"])
        #expect(reloaded.pendingCount == 0)
    }

    @Test func cpuLoadUsesTheChangeBetweenReadings() {
        #expect(SystemStats.load(from: .init(busy: 100, total: 1000), to: .init(busy: 150, total: 1200)) == 0.25)
        #expect(SystemStats.load(from: .init(busy: 100, total: 1000), to: .init(busy: 100, total: 1000)) == nil)
    }

    @Test func limitsKeepTheNewestNumbers() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("limits-\(UUID().uuidString).json")
        func write(_ session: Int, reset: Int) throws {
            try #"{"rate_limits":{"five_hour":{"used_percentage":\#(session),"resets_at":\#(reset)},"seven_day":{"used_percentage":8,"resets_at":3000}}}"#
                .write(to: file, atomically: true, encoding: .utf8)
        }
        let limits = ClaudeLimits(file: file)
        limits.refresh()
        #expect(limits.session == nil)
        try write(18, reset: 1000)
        limits.refresh()
        #expect(limits.session?.used == 0.18 && limits.week?.used == 0.08)
        // An idle session repeats an older value, then one without limits writes
        try write(12, reset: 1000)
        limits.refresh()
        #expect(limits.session?.used == 0.18)
        try "{}".write(to: file, atomically: true, encoding: .utf8)
        limits.refresh()
        #expect(limits.session?.used == 0.18)
        #expect(limits.session?.current(now: Date(timeIntervalSince1970: 1001)).used == 0)
        try write(2, reset: 2000)
        limits.refresh()
        #expect(limits.session?.used == 0.02)
    }

    @Test func memoryIsWithinTheInstalledAmount() throws {
        let stats = SystemStats()
        stats.refresh()
        let memory = try #require(stats.memory)
        #expect(memory.used > 0 && memory.used <= memory.total)
    }

    @Test func calendarGridAndEventDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        func date(_ day: Int, _ hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
        }
        // 1 December 2026 is a Tuesday
        let grid = CalendarStore.grid(for: date(22), calendar: calendar)
        #expect(grid.first == .some(nil) && grid[1] == date(1) && grid.compactMap(\.self).count == 31)

        let trip = CalendarEvent(id: "a", title: "Trip", start: date(10, 20), end: date(12), isAllDay: false, color: nil)
        #expect([9, 10, 11, 12].map { trip.occurs(on: date($0), calendar: calendar) } == [false, true, true, false])
        let instant = CalendarEvent(id: "b", title: "Call", start: date(12), end: date(12), isAllDay: false, color: nil)
        #expect(instant.occurs(on: date(12), calendar: calendar) && !instant.occurs(on: date(11), calendar: calendar))
    }

    @Test func theTrayTabReachesSavedLayoutsOnce() {
        let saved = #"[{"id":"home","name":"Mine","symbol":"star","isHidden":false,"widgets":["todos"]}]"#
        defaults.set(Data(saved.utf8), forKey: "layout.tabs")
        defaults.set(2, forKey: "layout.version")
        let layout = NotchLayout(defaults: defaults)
        #expect(layout.tab("home")?.widgets == [.todos])
        #expect(layout.tab("calendar") == nil)
        #expect(layout.trayTab == "tray")
        #expect(layout.tab("tray")?.widgets == [.tray, .clipboard])
        layout.remove("tray")
        #expect(NotchLayout(defaults: defaults).trayTab == nil)
    }
}
