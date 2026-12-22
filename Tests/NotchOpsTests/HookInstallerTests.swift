import Foundation
import Testing
@testable import NotchOps

@MainActor @Suite struct HookInstallerTests {
    let directory: URL
    var settings: URL { directory.appendingPathComponent("settings.json") }

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func commands() throws -> [String] {
        let hooks = try #require(HookInstaller.readSettings(at: settings)?["hooks"] as? [String: [[String: Any]]])
        return hooks.values.flatMap { $0 }.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }.compactMap { $0["command"] as? String }
    }

    @Test func unreadableSettingsAreLeftUntouched() throws {
        try "{ broken".write(to: settings, atomically: true, encoding: .utf8)
        HookInstaller.updateSettings(at: settings)
        #expect(try String(contentsOf: settings, encoding: .utf8) == "{ broken")
    }

    @Test func keepsOtherSettingsAndVibeNotchHooks() throws {
        let other = "python3 '/x/claude-island-state.py'"
        try #"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"\#(other)"}]}]}}"#
            .write(to: settings, atomically: true, encoding: .utf8)
        HookInstaller.updateSettings(at: settings)
        let first = try Data(contentsOf: settings)
        HookInstaller.updateSettings(at: settings)

        #expect(try Data(contentsOf: settings) == first)
        #expect(HookInstaller.readSettings(at: settings)?["model"] as? String == "opus")
        #expect(try commands().contains(other))
        #expect(try commands().contains { $0.contains("notchops-state.py") })
        #expect(FileManager.default.fileExists(atPath: settings.path + ".notchops-backup"))
    }

    @Test func symlinkedSettingsStayLinked() throws {
        let real = directory.appendingPathComponent("dotfiles.json")
        try "{}".write(to: real, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: real)
        HookInstaller.updateSettings(at: settings)
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: settings.path)) != nil)
        #expect(try commands().isEmpty == false)
    }

    @Test func danglingSymlinkCreatesItsTarget() throws {
        try FileManager.default.createSymbolicLink(atPath: settings.path, withDestinationPath: "later.json")
        HookInstaller.updateSettings(at: settings)
        #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: settings.path)) == "later.json")
        #expect(try commands().isEmpty == false)
    }

    @Test func backupAndSettingsStayPrivate() throws {
        try "{}".write(to: settings, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settings.path)
        HookInstaller.updateSettings(at: settings)
        for path in [settings.path, settings.path + ".notchops-backup"] {
            let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
            #expect(mode == 0o600)
        }
    }

    @Test func emptySettingsCountAsMissing() throws {
        try Data().write(to: settings)
        HookInstaller.updateSettings(at: settings)
        #expect(try commands().isEmpty == false)
    }

    @Test func failedWriteIsReported() throws {
        try "{}".write(to: settings, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
        #expect(HookInstaller.writeSettings(["a": 1], to: settings) == false)
        #expect(HookInstaller.readSettings(at: settings)?.isEmpty == true)
    }
}
