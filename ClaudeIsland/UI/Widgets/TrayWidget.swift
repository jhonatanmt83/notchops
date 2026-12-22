//
//  TrayWidget.swift
//  NotchOps
//
//  Drop files here, drag them out later, or send them by AirDrop
//

import AppKit
import QuickLookThumbnailing
import SwiftUI

struct TrayWidget: View {
    @ObservedObject private var tray = TrayStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetTitle(text: "Tray", detail: tray.items.isEmpty ? nil : "\(tray.items.count)")
            if tray.items.isEmpty {
                Label("Drop files here", systemImage: "tray.and.arrow.down")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 6)], spacing: 6) {
                        ForEach(tray.items) { TrayCell(item: $0, tray: tray) }
                    }
                }
                HStack(spacing: 6) {
                    WidgetButton(title: "AirDrop") { AirDrop.send(tray.available) }
                        .disabled(tray.available.isEmpty)
                    WidgetButton(title: "Clear") { tray.clear() }
                        .help("Empties the tray. Your files stay where they are.")
                }
            }
        }
        .overlay {
            if tray.items.isEmpty || tray.isTargeted {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        tray.isTargeted ? TerminalColors.amber : .white.opacity(0.15),
                        style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                    )
                    .padding(.top, tray.items.isEmpty ? 22 : -4)
                    .padding(.horizontal, tray.items.isEmpty ? 0 : -6)
                    .allowsHitTesting(false)
            }
        }
        .onAppear { tray.refresh() }
    }
}

private struct TrayCell: View {
    let item: TrayItem
    let tray: TrayStore

    @State private var thumbnail: NSImage?
    @State private var isHovered = false

    private var image: NSImage { thumbnail ?? NSWorkspace.shared.icon(forFile: item.url.path) }

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 44, height: 44)
            Text(item.name)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(isHovered ? 0.1 : 0)))
        .opacity(item.isMissing ? 0.35 : 1)
        .overlay {
            if !item.isMissing { FileDragSource(url: item.url, image: image) }
        }
        .overlay(alignment: .topTrailing) {
            if isHovered {
                Button { tray.remove(item.id) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Remove from the tray")
                .accessibilityLabel("Remove \(item.name) from the tray")
            }
        }
        .onHover { isHovered = $0 }
        .help(item.isMissing ? "\(item.name) is no longer there" : item.name)
        .task(id: item.url) {
            guard !item.isMissing else { return }
            let request = QLThumbnailGenerator.Request(
                fileAt: item.url, size: CGSize(width: 44, height: 44), scale: 2, representationTypes: .thumbnail
            )
            thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
    }
}

@MainActor
private enum AirDrop {
    private static var service: NSSharingService?

    static func send(_ urls: [URL]) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            NSSound.beep()
            return
        }
        self.service = service
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }
}

// MARK: - Dragging out

/// AppKit does the dragging because it can promise to copy only: a drop on a
/// Finder folder must never move the original away.
private struct FileDragSource: NSViewRepresentable {
    let url: URL
    let image: NSImage

    func makeNSView(context: Context) -> FileDragView { FileDragView() }

    func updateNSView(_ view: FileDragView, context: Context) {
        view.url = url
        view.image = image
    }
}

final class FileDragView: NSView, NSDraggingSource {
    var url: URL?
    var image: NSImage?
    let sourceOperationMask: NSDragOperation = .copy

    private var start: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        start = event.locationInWindow
        if event.clickCount == 2, let url { NSWorkspace.shared.open(url) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start, let url, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else { return }
        self.start = nil
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(NSRect(x: bounds.midX - 22, y: bounds.midY - 14, width: 44, height: 44), contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open", action: #selector(openFile), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Show in Finder", action: #selector(showInFinder), keyEquivalent: "").target = self
        return menu
    }

    @objc private func openFile() { if let url { NSWorkspace.shared.open(url) } }
    @objc private func showInFinder() { if let url { NSWorkspace.shared.activateFileViewerSelecting([url]) } }

    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation { sourceOperationMask }

    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        EventMonitors.shared.ownFileDrag(at: screenPoint, isOver: false)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        EventMonitors.shared.ownFileDrag(at: screenPoint, isOver: true)
    }
}
