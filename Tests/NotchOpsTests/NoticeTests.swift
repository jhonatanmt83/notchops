import Foundation
import Testing
@testable import NotchOps

@MainActor
@Suite struct NoticeTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("notchops-notices-\(UUID().uuidString)")
    let now = ISO8601DateFormatter().date(from: "2026-01-01T12:00:00Z")!
    var folder: URL { root.appendingPathComponent("notices") }
    var aws: URL { root.appendingPathComponent("aws") }
    var center: NoticeCenter { NoticeCenter(folder: folder, awsFolder: aws) }

    private func write(_ text: String, to path: String) throws {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    private func writeAws(role: String, token: String) throws {
        try write(#"{"ProviderType":"sso","Credentials":{"Expiration":"\#(role)"}}"#, to: "aws/cli/cache/a.json")
        try write(#"{"startUrl":"https://example.com","expiresAt":"\#(token)"}"#, to: "aws/sso/cache/a.json")
        try write(#"{"clientId":"x","expiresAt":"2026-03-01T00:00:00Z"}"#, to: "aws/sso/cache/registration.json")
    }

    // MARK: Script notices

    @Test func readsNoticesMostSeriousFirst() throws {
        try write(#"{"title":"Backup done"}"#, to: "notices/a.json")
        try write(#"{"title":"Site down","message":"503","level":"error","url":"https://example.com/x"}"#, to: "notices/b.json")
        let center = center
        center.refresh(now: now)
        #expect(center.notices.map(\.title) == ["Site down", "Backup done"])
        #expect(center.notices.first?.url?.absoluteString == "https://example.com/x")
        #expect(center.notices.last?.level == .info)
    }

    @Test func ignoresUnusableFiles() throws {
        try write(#"{"title":"half"#, to: "notices/partial.json")
        try write(#"{"title":"  "}"#, to: "notices/blank.json")
        try write(#"{"title":"text"}"#, to: "notices/note.txt")
        try write(#"{"title":"\#(String(repeating: "a", count: NoticeCenter.maxFileSize))"}"#, to: "notices/huge.json")
        try write(#"{"title":"old","expires_at":"2026-01-01T11:59:00Z"}"#, to: "notices/old.json")
        let center = center
        center.refresh(now: now)
        #expect(center.notices.isEmpty)
    }

    @Test(arguments: ["file:///etc/passwd", "x-apple.systempreferences:a", "javascript:alert(1)", "https:"])
    func onlyWebLinksOpen(link: String) {
        let notice = Notice.parse(Data(#"{"title":"t","url":"\#(link)"}"#.utf8), id: "a")
        #expect(notice != nil && notice?.url == nil)
    }

    @Test func dismissRemovesOnlyThatFile() throws {
        try write(#"{"title":"a"}"#, to: "notices/a.json")
        try write(#"{"title":"b"}"#, to: "notices/b.json")
        let center = center
        center.refresh(now: now)
        center.dismiss(center.notices[0])
        center.refresh(now: now)
        #expect(center.notices.map(\.id) == ["b.json"])
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("a.json").path))
    }

    // MARK: AWS

    @Test func usesTheLaterOfRoleAndToken() throws {
        try writeAws(role: "2026-01-01T20:00:00Z", token: "2026-01-01T13:00:00Z")
        #expect(AwsSession.read(directory: aws)?.label(now: now) == "AWS 8h 0m")
        try writeAws(role: "2026-01-01T12:10:00+00:00", token: "2026-01-01T12:45:00Z")
        #expect(AwsSession.read(directory: aws)?.label(now: now) == "AWS 45m")
    }

    @Test func noLoginMeansNoSession() throws {
        #expect(AwsSession.read(directory: aws) == nil)
        try write(#"{"clientId":"x","expiresAt":"2026-03-01T00:00:00Z"}"#, to: "aws/sso/cache/registration.json")
        #expect(AwsSession.read(directory: aws) == nil)
    }

    @Test func warnsOnceBeforeAndOnceAfterExpiry() throws {
        try writeAws(role: "2026-01-01T12:20:00Z", token: "2026-01-01T12:00:00Z")
        let center = center
        center.refresh(now: now)
        #expect(center.notices.isEmpty)

        center.refresh(now: now + 6 * 60)
        let warning = try #require(center.notices.first)
        #expect(warning.level == .warning)
        center.refresh(now: now + 10 * 60)
        #expect(center.notices == [warning])
        center.dismiss(warning)
        center.refresh(now: now + 11 * 60)
        #expect(center.notices.isEmpty)

        center.refresh(now: now + 21 * 60)
        #expect(center.notices.first?.level == .error)
        #expect(center.aws?.label(now: now + 21 * 60) == "AWS expired")
        center.refresh(now: now + 51 * 60)
        #expect(center.notices.isEmpty)
    }
}
