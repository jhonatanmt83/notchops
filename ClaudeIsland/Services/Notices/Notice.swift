//
//  Notice.swift
//  NotchOps
//
//  An alert raised by a local script or by NotchOps itself
//

import Foundation

struct Notice: Identifiable, Hashable {
    enum Level: String, Decodable {
        case info, warning, error

        var rank: Int {
            switch self {
            case .error: return 0
            case .warning: return 1
            case .info: return 2
            }
        }
    }

    /// Marks notices from NotchOps itself; script notices are named after a .json file
    static let ownPrefix = "notchops:"
    static let awsId = ownPrefix + "aws"

    /// File name for script notices
    let id: String
    let title: String
    var message: String? = nil
    var level: Level = .info
    var url: URL? = nil
    var expiresAt: Date? = nil

    private struct File: Decodable {
        let title: String
        let message: String?
        let level: String?
        let url: String?
        let expires_at: String?
    }

    /// Returns nil for anything incomplete, such as a file still being written.
    static func parse(_ data: Data, id: String) -> Notice? {
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { return nil }
        let title = file.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        // Only web links: a file must not be able to open apps or local paths
        let url = file.url.flatMap(URL.init(string:)).flatMap {
            ["http", "https"].contains($0.scheme?.lowercased() ?? "") && $0.host() != nil ? $0 : nil
        }
        return Notice(
            id: id,
            title: title,
            message: file.message,
            level: file.level.flatMap(Level.init(rawValue:)) ?? .info,
            url: url,
            expiresAt: file.expires_at.flatMap { ISO8601DateFormatter().date(from: $0) }
        )
    }
}
