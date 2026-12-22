//
//  NoticeViews.swift
//  NotchOps
//
//  Notice rows and the AWS session label
//

import SwiftUI

extension Notice.Level {
    var color: Color {
        switch self {
        case .info: return .white.opacity(0.6)
        case .warning: return TerminalColors.amber
        case .error: return TerminalColors.red
        }
    }

    var symbol: String {
        switch self {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }
}

struct NoticeRow: View {
    let notice: Notice
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: notice.level.symbol)
                .font(.system(size: 12))
                .foregroundColor(notice.level.color)
                .frame(width: 16, height: 16)

            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(2)
                if let message = notice.message, !message.isEmpty {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(3)
                }
            }

            Spacer(minLength: 0)

            if let url = notice.url {
                Link("Open", destination: url)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
                    .help(url.absoluteString)
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.white.opacity(0.4))
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
    }
}

struct AwsLabel: View {
    let session: AwsSession
    let now: Date

    var body: some View {
        Text(session.label(now: now))
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundColor(session.color(now: now))
            .help("Ends at \(session.expiresAt.formatted(date: .abbreviated, time: .shortened))")
    }
}

extension AwsSession {
    func color(now: Date) -> Color {
        let left = expiresAt.timeIntervalSince(now)
        if left <= 0 { return .white.opacity(0.35) }
        return left <= Self.warningTime ? TerminalColors.amber : .white.opacity(0.7)
    }
}
