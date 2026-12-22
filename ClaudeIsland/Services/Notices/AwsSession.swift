//
//  AwsSession.swift
//  NotchOps
//
//  How long the current AWS SSO login keeps working
//

import Foundation

struct AwsSession: Equatable {
    let expiresAt: Date

    /// How early to warn, and how long to keep saying that it expired.
    static let warningTime: TimeInterval = 15 * 60
    static let expiredTime: TimeInterval = 30 * 60

    /// Only the dates are declared, so the credentials next to them are never kept.
    private struct RoleCache: Decodable {
        struct Credentials: Decodable { let Expiration: String }
        let ProviderType: String?
        let Credentials: Credentials
    }

    private struct TokenCache: Decodable {
        let expiresAt: String
        let startUrl: String
    }

    /// Reads the caches the AWS CLI keeps under `~/.aws`.
    ///
    /// The SSO token usually lasts an hour and renews itself, while the role
    /// credentials obtained with it last for hours, so the later date is the
    /// one that says how long commands keep working.
    static func read(directory: URL) -> AwsSession? {
        let decoder = JSONDecoder()
        let roles = jsonFiles(in: directory.appendingPathComponent("cli/cache")).compactMap { data -> Date? in
            guard let cache = try? decoder.decode(RoleCache.self, from: data), cache.ProviderType == "sso" else { return nil }
            return date(cache.Credentials.Expiration)
        }
        // The client registration sits in the same folder but has no startUrl
        let tokens = jsonFiles(in: directory.appendingPathComponent("sso/cache")).compactMap { data -> Date? in
            (try? decoder.decode(TokenCache.self, from: data)).flatMap { date($0.expiresAt) }
        }
        return (roles + tokens).max().map(AwsSession.init)
    }

    func remainingText(now: Date) -> String {
        let minutes = Int((expiresAt.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "Expired" }
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
    }

    func label(now: Date) -> String { "AWS " + remainingText(now: now).lowercased() }

    /// The text holds no countdown, so it stays the same notice while time passes.
    func notice(now: Date) -> Notice? {
        let left = expiresAt.timeIntervalSince(now)
        guard left <= Self.warningTime, left > -Self.expiredTime else { return nil }
        let time = expiresAt.formatted(date: .omitted, time: .shortened)
        return left > 0
            ? Notice(id: Notice.awsId, title: "AWS session ends at \(time)", message: "Log in again to keep working.", level: .warning)
            : Notice(id: Notice.awsId, title: "AWS session expired", message: "It ended at \(time).", level: .error)
    }

    private static func date(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text.replacingOccurrences(of: "UTC", with: "Z"))
    }

    private static func jsonFiles(in folder: URL) -> [Data] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { try? Data(contentsOf: $0) }
    }
}
