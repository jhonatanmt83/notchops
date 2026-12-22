import AppKit
import Foundation
import Testing
@testable import NotchOps

@MainActor
@Suite struct TrayTests {
    let defaults = UserDefaults(suiteName: "notchops-tests-\(UUID().uuidString)")!
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("tray-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func file(_ name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data("x".utf8).write(to: url)
        return url
    }

    @Test func keepsFilesOnceAndAcrossRestarts() throws {
        let a = try file("a.txt"), b = try file("b.txt")
        let tray = TrayStore(defaults: defaults)
        tray.add([a, b, a, URL(string: "https://example.com")!])
        tray.add([b])
        #expect(tray.items.map(\.name) == ["a.txt", "b.txt"])
        #expect(TrayStore(defaults: defaults).items == tray.items)
    }

    @Test func removingNeverTouchesTheFile() throws {
        let a = try file("a.txt"), b = try file("b.txt")
        let tray = TrayStore(defaults: defaults)
        tray.add([a, b])
        tray.remove(tray.items[0].id)
        #expect(tray.items.map(\.name) == ["b.txt"])
        tray.clear()
        #expect(TrayStore(defaults: defaults).items.isEmpty)
        #expect(FileManager.default.fileExists(atPath: a.path) && FileManager.default.fileExists(atPath: b.path))
    }

    @Test func followsMovedFilesAndMarksDeletedOnes() throws {
        let a = try file("a.txt"), b = try file("b.txt")
        let tray = TrayStore(defaults: defaults)
        tray.add([a, b])
        try FileManager.default.moveItem(at: a, to: folder.appendingPathComponent("renamed.txt"))
        try FileManager.default.removeItem(at: b)
        tray.refresh()
        #expect(tray.items.map(\.name) == ["renamed.txt", "b.txt"])
        #expect(tray.items.map(\.isMissing) == [false, true])
        #expect(tray.available.map(\.lastPathComponent) == ["renamed.txt"])
    }

    @Test func draggingFilesOpensTheTrayWithoutChangingTheLastTab() {
        let layout = NotchLayout(defaults: defaults)
        let model = NotchViewModel(
            deviceNotchRect: CGRect(x: 650, y: 0, width: 200, height: 32),
            screenRect: CGRect(x: 0, y: 0, width: 1500, height: 1000),
            windowHeight: 750, hasPhysicalNotch: true, layout: layout
        )
        model.openForFiles()
        #expect(model.status == .opened)
        #expect(model.openReason == .drag)
        #expect(model.selectedTab == "tray")
        model.notchClose()
        #expect(model.selectedTab == "home")

        layout.toggleHidden("tray")
        model.openForFiles()
        #expect(model.status == .closed)
        layout.toggle(.tray, in: "home")
        model.openForFiles()
        #expect(model.selectedTab == "home")
    }

    /// The window is much larger than the panel, and would catch the drop.
    @Test func filesDraggedOutReachTheAppsBehind() {
        let model = NotchViewModel(
            deviceNotchRect: CGRect(x: 650, y: 0, width: 200, height: 32),
            screenRect: CGRect(x: 0, y: 0, width: 1500, height: 1000),
            windowHeight: 750, hasPhysicalNotch: true, layout: NotchLayout(defaults: defaults)
        )
        let inside = CGPoint(x: 750, y: 900), desktop = CGPoint(x: 100, y: 500)
        model.notchOpen(reason: .click)
        model.handleMouseMove(desktop, isDraggingFiles: false)
        #expect(!model.letsFilesThrough, "clicks outside still close the panel")
        model.handleMouseMove(inside, isDraggingFiles: true)
        #expect(!model.letsFilesThrough)
        model.handleMouseMove(desktop, isDraggingFiles: true)
        #expect(model.letsFilesThrough)
        model.handleMouseMove(inside, isDraggingFiles: true)
        #expect(!model.letsFilesThrough)
        model.handleMouseMove(desktop, isDraggingFiles: true)
        model.handleMouseMove(desktop, isDraggingFiles: false)
        #expect(!model.letsFilesThrough)
        model.handleMouseMove(desktop, isDraggingFiles: true)
        model.notchClose()
        #expect(!model.letsFilesThrough)
    }

    @Test func otherAppsCanOnlyCopy() {
        #expect(FileDragView().sourceOperationMask == .copy)
    }
}
