//
//  ClipboardWidget.swift
//  NotchOps
//
//  Recent copies; a click copies one again
//

import AppKit
import SwiftUI

struct ClipboardWidget: View {
    @ObservedObject private var store = ClipboardStore.shared
    @State private var copied: ClipboardEntry.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetTitle(text: "Clipboard", detail: store.entries.isEmpty ? nil : "\(store.entries.count)")
            if !store.isAllowed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("To keep recent copies, allow NotchOps to paste from other apps.")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                    WidgetButton(title: "Allow access") { store.requestAccess() }
                }
            } else if store.entries.isEmpty {
                Text("What you copy appears here")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(store.entries) { entry in
                            ClipboardRow(entry: entry, isCopied: copied == entry.id) {
                                withAnimation(.easeOut(duration: 0.2)) { store.copy(entry.id) }
                                copied = entry.id
                            } onRemove: {
                                store.remove(entry.id)
                            }
                        }
                    }
                }
                WidgetButton(title: "Clear") { store.clear() }
            }
        }
        .task(id: copied) {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = nil }
        }
    }
}

private struct ClipboardRow: View {
    let entry: ClipboardEntry
    let isCopied: Bool
    let onCopy: () -> Void
    let onRemove: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onCopy) {
                HStack(spacing: 6) {
                    preview
                    Spacer(minLength: 0)
                    if isCopied {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(TerminalColors.green)
                            .accessibilityLabel("Copied")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Copy again")
            if isHovered {
                Button(action: onRemove) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(isHovered ? 0.1 : 0)))
        .onHover { isHovered = $0 }
    }

    @ViewBuilder
    private var preview: some View {
        switch entry.content {
        case .text(let text):
            Text(text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " "))
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
        case .image(let data, _):
            if let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 90, maxHeight: 32, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .accessibilityLabel("Image")
            }
        }
    }
}
