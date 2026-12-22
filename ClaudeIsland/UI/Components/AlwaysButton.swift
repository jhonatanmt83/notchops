//
//  AlwaysButton.swift
//  NotchOps
//

import SwiftUI

/// Approves the request and keeps the rule Claude Code suggested.
struct AlwaysButton: View {
    /// The exact rule, so the user knows what stays allowed
    let label: String
    let fontSize: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Always")
                .font(.system(size: fontSize, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, fontSize)
                .padding(.vertical, fontSize * 0.55)
                .background(TerminalColors.green.opacity(0.35))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Always allow \(label)")
        .accessibilityHint("Always allow \(label)")
    }
}
