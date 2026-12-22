//
//  TabBar.swift
//  NotchOps
//
//  Tabs shown below the opened notch
//

import SwiftUI

struct TabBar: View {
    let tabs: [NotchTab]
    let selected: String
    /// Tabs that want attention
    let badges: [String: Color]
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                Button { onSelect(tab.id) } label: { label(tab) }
                    .buttonStyle(.plain)
                    .help(tab.name)
                    .accessibilityLabel(tab.name)
            }
        }
        .padding(4)
        .background(Capsule().fill(.black))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1)))
    }

    private func label(_ tab: NotchTab) -> some View {
        let isSelected = tab.id == selected
        return HStack(spacing: 6) {
            Image(systemName: tab.symbol)
                .font(.system(size: 12, weight: .medium))
                .overlay(alignment: .topTrailing) {
                    if let color = badges[tab.id] {
                        Circle().fill(color).frame(width: 6, height: 6).offset(x: 4, y: -3)
                    }
                }
            if isSelected, !tab.name.isEmpty {
                Text(tab.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
            }
        }
        .foregroundColor(.white.opacity(isSelected ? 1 : 0.5))
        .padding(.horizontal, 11)
        .frame(height: 26)
        .background(Capsule().fill(Color.white.opacity(isSelected ? 0.16 : 0)))
        .contentShape(Capsule())
    }
}
