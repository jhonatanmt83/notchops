//
//  EventMonitors.swift
//  ClaudeIsland
//
//  Singleton that aggregates all event monitors
//

import AppKit
import Combine

class EventMonitors {
    static let shared = EventMonitors()

    let mouseLocation = CurrentValueSubject<CGPoint, Never>(.zero)
    let mouseDown = PassthroughSubject<NSEvent, Never>()

    /// The button is down and the thing being dragged is a file
    private(set) var isDraggingFiles = false
    /// The drag pasteboard changes when a drag starts, and keeps the last one after it ends
    private var dragCount = NSPasteboard(name: .drag).changeCount

    private var mouseMoveMonitor: EventMonitor?
    private var mouseDownMonitor: EventMonitor?
    private var mouseDraggedMonitor: EventMonitor?

    private init() {
        setupMonitors()
    }

    private func setupMonitors() {
        mouseMoveMonitor = EventMonitor(mask: .mouseMoved) { [weak self] _ in
            self?.isDraggingFiles = false
            self?.mouseLocation.send(NSEvent.mouseLocation)
        }
        mouseMoveMonitor?.start()

        mouseDownMonitor = EventMonitor(mask: .leftMouseDown) { [weak self] event in
            self?.isDraggingFiles = false
            self?.dragCount = NSPasteboard(name: .drag).changeCount
            self?.mouseDown.send(event)
        }
        mouseDownMonitor?.start()

        mouseDraggedMonitor = EventMonitor(mask: .leftMouseDragged) { [weak self] _ in
            let pasteboard = NSPasteboard(name: .drag)
            if let self, pasteboard.changeCount != self.dragCount {
                self.dragCount = pasteboard.changeCount
                self.isDraggingFiles = pasteboard.types?.contains(.fileURL) == true
            }
            self?.mouseLocation.send(NSEvent.mouseLocation)
        }
        mouseDraggedMonitor?.start()
    }

    /// Mouse monitors do not see the drags that start in this app
    func ownFileDrag(at location: CGPoint, isOver: Bool) {
        isDraggingFiles = !isOver
        mouseLocation.send(location)
    }

    deinit {
        mouseMoveMonitor?.stop()
        mouseDownMonitor?.stop()
        mouseDraggedMonitor?.stop()
    }
}
