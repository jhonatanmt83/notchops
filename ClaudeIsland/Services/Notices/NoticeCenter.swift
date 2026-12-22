//
//  NoticeCenter.swift
//  NotchOps
//
//  Collects script notices and the AWS session status
//

import Combine
import Foundation

@MainActor
final class NoticeCenter: ObservableObject {
    static let shared = NoticeCenter()

    @Published private(set) var notices: [Notice] = []
    @Published private(set) var aws: AwsSession?
    /// Published so that countdowns redraw
    @Published private(set) var now = Date()

    nonisolated static let maxFileSize = 64 * 1024

    private let folder: URL
    private let awsFolder: URL
    private var dismissedAws: Notice?
    private var own: [String: Notice] = [:]
    private var timer: Timer?

    init(folder: URL? = nil, awsFolder: URL? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.folder = folder ?? home.appendingPathComponent(".notchops/notices")
        self.awsFolder = awsFolder ?? home.appendingPathComponent(".aws")
    }

    func start() {
        guard timer == nil else { return }
        try? FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh(now: Date = Date()) {
        let session = AwsSession.read(directory: awsFolder)
        var found = readFolder().filter { $0.expiresAt.map { $0 > now } ?? true }
        found += own.values
        if let notice = session?.notice(now: now), notice != dismissedAws {
            found.append(notice)
        }
        found.sort { ($0.level.rank, $0.id) < ($1.level.rank, $1.id) }

        // Publish only real changes, so an idle notch does not redraw
        if session != aws { aws = session }
        if found != notices { notices = found }
        if session != nil, Int(now.timeIntervalSince1970 / 60) != Int(self.now.timeIntervalSince1970 / 60) { self.now = now }
    }

    /// Show a notice from NotchOps itself, replacing the one with the same id
    func post(_ notice: Notice) {
        own[notice.id] = notice
        refresh()
    }

    func clear(_ id: String) {
        guard own.removeValue(forKey: id) != nil else { return }
        notices.removeAll { $0.id == id }
    }

    func dismiss(_ notice: Notice) {
        if notice.id == Notice.awsId {
            dismissedAws = notice
        } else if own.removeValue(forKey: notice.id) == nil {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(notice.id))
        }
        notices.removeAll { $0.id == notice.id }
    }

    private func readFolder() -> [Notice] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )) ?? []
        return files.compactMap { file in
            guard file.pathExtension == "json",
                  let values = try? file.resourceValues(forKeys: keys),
                  values.isRegularFile == true, (values.fileSize ?? 0) <= Self.maxFileSize,
                  let data = try? Data(contentsOf: file) else { return nil }
            return Notice.parse(data, id: file.lastPathComponent)
        }
    }
}
