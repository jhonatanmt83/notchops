//
//  CustomizeView.swift
//  NotchOps
//
//  Create, order and fill tabs
//

import SwiftUI

struct CustomizeView: View {
    @ObservedObject var layout: NotchLayout
    let onBack: () -> Void
    @State private var editing: String?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 4) {
                MenuRow(icon: "chevron.left", label: "Back", action: onBack)

                ForEach(layout.tabs) { tab in
                    row(tab)
                    if editing == tab.id, tab.isBoard { editor(tab) }
                }

                MenuRow(icon: "plus", label: "Add tab") { editing = layout.addTab().id }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func row(_ tab: NotchTab) -> some View {
        HStack(spacing: 10) {
            Image(systemName: tab.symbol).font(.system(size: 12)).frame(width: 18)
            Text(tab.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Spacer()
            if tab.isBoard {
                WidgetButton(title: editing == tab.id ? "Done" : "Edit", isOn: editing == tab.id) {
                    editing = editing == tab.id ? nil : tab.id
                }
            }
            icon("chevron.up", "Move \(tab.name) up", enabled: tab != layout.tabs.first) { layout.move(tab.id, by: -1) }
            icon("chevron.down", "Move \(tab.name) down", enabled: tab != layout.tabs.last) { layout.move(tab.id, by: 1) }
            icon(tab.isHidden ? "eye.slash" : "eye", tab.isHidden ? "Show \(tab.name)" : "Hide \(tab.name)",
                 enabled: tab.id != NotchTab.agentsId) { layout.toggleHidden(tab.id) }
        }
        .foregroundColor(.white.opacity(tab.isHidden ? 0.35 : 0.85))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
    }

    private func editor(_ tab: NotchTab) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("", text: Binding(get: { tab.name }, set: { layout.rename(tab.id, to: $0) }),
                      prompt: Text("Name").foregroundColor(.white.opacity(0.4)))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.1)))

            HStack(spacing: 4) {
                ForEach(NotchTab.symbols, id: \.self) { symbol in
                    Button { layout.setSymbol(tab.id, to: symbol) } label: {
                        Image(systemName: symbol)
                            .font(.system(size: 12))
                            .foregroundColor(symbol == tab.symbol ? TerminalColors.amber : .white.opacity(0.6))
                            .frame(width: 28, height: 24)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(symbol == tab.symbol ? 0.14 : 0)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(symbol)
                }
            }

            HStack(spacing: 6) {
                ForEach(Widget.allCases) { widget in
                    WidgetButton(title: widget.name, isOn: tab.widgets.contains(widget)) { layout.toggle(widget, in: tab.id) }
                }
            }

            HStack {
                Text("Widgets appear in the order you turn them on.")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.4))
                Spacer()
                Button("Delete tab") {
                    editing = nil
                    layout.remove(tab.id)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(TerminalColors.red)
            }
        }
        .padding(12)
    }

    private func icon(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.25)
        .accessibilityLabel(label)
    }
}
