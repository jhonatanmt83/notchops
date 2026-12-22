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
        #expect(layout.visibleTabs.map(\.name) == ["Home", "Agents", "Alerts"])
        let tab = layout.addTab()
        layout.rename(tab.id, to: "Stores")
        layout.setSymbol(tab.id, to: "cart")
        layout.toggle(.todos, in: tab.id)
        layout.toggle(.aws, in: tab.id)
        layout.move(tab.id, by: -1)
        layout.toggleHidden(NotchTab.alertsId)

        let reloaded = NotchLayout(defaults: defaults)
        #expect(reloaded.tabs == layout.tabs)
        #expect(reloaded.visibleTabs.map(\.name) == ["Home", "Agents", "Stores"])
        #expect(reloaded.tab(tab.id)?.widgets == [.todos, .aws])
        #expect(reloaded.showsAlertsTab == false)
    }

    @Test func agentsCannotBeHiddenOrDeleted() {
        let layout = NotchLayout(defaults: defaults)
        layout.toggleHidden(NotchTab.agentsId)
        layout.remove(NotchTab.agentsId)
        layout.remove(NotchTab.alertsId)
        layout.remove("home")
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
}
