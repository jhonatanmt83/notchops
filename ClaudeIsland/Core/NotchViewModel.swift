//
//  NotchViewModel.swift
//  ClaudeIsland
//
//  State management for the dynamic island
//

import AppKit
import Combine
import SwiftUI

enum NotchStatus: Equatable {
    case closed
    case opened
    case popping
}

enum NotchOpenReason {
    case click
    case hover
    case notification
    case drag
    case boot
    case unknown
}

enum NotchContentType: Equatable {
    case tab(String)
    case menu
    case customize
    case chat(SessionState)

    var id: String {
        switch self {
        case .tab(let id): return "tab-\(id)"
        case .customize: return "customize"
        case .menu: return "menu"
        case .chat(let session): return "chat-\(session.sessionId)"
        }
    }
}

@MainActor
class NotchViewModel: ObservableObject {
    // MARK: - Published State

    @Published var status: NotchStatus = .closed
    @Published var openReason: NotchOpenReason = .unknown
    @Published var contentType: NotchContentType
    @Published var isHovering: Bool = false
    /// The transparent window covers much more than the panel. While a file is
    /// dragged outside the panel, the drop belongs to the app behind.
    @Published private(set) var letsFilesThrough = false

    // MARK: - Dependencies

    private let screenSelector = ScreenSelector.shared
    private let soundSelector = SoundSelector.shared
    private let claudeDirSelector = ClaudeDirSelector.shared
    let layout: NotchLayout

    // MARK: - Geometry

    let geometry: NotchGeometry
    let spacing: CGFloat = 12
    let hasPhysicalNotch: Bool

    var deviceNotchRect: CGRect { geometry.deviceNotchRect }
    var screenRect: CGRect { geometry.screenRect }
    var windowHeight: CGFloat { geometry.windowHeight }

    /// Dynamic opened size based on content type
    var openedSize: CGSize {
        switch contentType {
        case .chat:
            // Large size for chat view
            return CGSize(
                width: min(screenRect.width * 0.5, 600),
                height: 580
            )
        case .menu:
            // Base height covers all static rows (Back, 3 picker rows, 3 toggles,
            // Accessibility, Update, GitHub, Quit + 4 dividers + padding).
            // Picker expansion deltas added on top when expanded.
            return CGSize(
                width: min(screenRect.width * 0.4, 480),
                height: 580
                    + screenSelector.expandedPickerHeight
                    + soundSelector.expandedPickerHeight
                    + claudeDirSelector.expandedPickerHeight
            )
        case .customize:
            return CGSize(width: min(screenRect.width * 0.4, 480), height: 520)
        case .tab(let id):
            // Every tab has the same height, so the tab bar stays under the pointer
            let widgets = (layout.tab(id)?.widgets ?? []).map(\.width).reduce(0, +)
            return CGSize(
                width: min(max(min(screenRect.width * 0.4, 480), widgets + 40), screenRect.width * 0.9),
                height: 260
            )
        }
    }

    /// Height taken by the tab bar below the panel
    var tabBarSpace: CGFloat { selectedTab == nil ? 0 : 46 }

    var selectedTab: String? {
        if case .tab(let id) = contentType { return id }
        return nil
    }

    /// Area where the pointer counts as inside. The geometry trims 30 points
    /// from the panel height, which would leave out part of the tab bar.
    private var pointerSize: CGSize {
        CGSize(width: openedSize.width, height: openedSize.height + (selectedTab == nil ? 0 : tabBarSpace + 30))
    }

    // MARK: - Animation

    var animation: Animation {
        .easeOut(duration: 0.25)
    }

    // MARK: - Private

    private var cancellables = Set<AnyCancellable>()
    private let events = EventMonitors.shared
    private var hoverTimer: DispatchWorkItem?

    // MARK: - Initialization

    init(
        deviceNotchRect: CGRect, screenRect: CGRect, windowHeight: CGFloat, hasPhysicalNotch: Bool,
        layout: NotchLayout? = nil
    ) {
        let layout = layout ?? .shared
        self.layout = layout
        self.contentType = .tab(layout.resolve(nil))
        self.geometry = NotchGeometry(
            deviceNotchRect: deviceNotchRect,
            screenRect: screenRect,
            windowHeight: windowHeight
        )
        self.hasPhysicalNotch = hasPhysicalNotch
        setupEventHandlers()
        observeSelectors()
    }

    private func observeSelectors() {
        layout.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        screenSelector.$isPickerExpanded
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        soundSelector.$isPickerExpanded
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        claudeDirSelector.$isPickerExpanded
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: - Event Handling

    private func setupEventHandlers() {
        events.mouseLocation
            .throttle(for: .milliseconds(50), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] location in
                guard let self else { return }
                self.handleMouseMove(location, isDraggingFiles: self.events.isDraggingFiles)
            }
            .store(in: &cancellables)

        events.mouseDown
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleMouseDown()
            }
            .store(in: &cancellables)
    }

    /// Whether we're in chat mode (sticky behavior)
    private var isInChatMode: Bool {
        if case .chat = contentType { return true }
        return false
    }

    /// The chat session we're viewing (persists across close/open)
    private var currentChatSession: SessionState?

    func handleMouseMove(_ location: CGPoint, isDraggingFiles: Bool) {
        let inNotch = geometry.isPointInNotch(location)
        let inOpened = status == .opened && geometry.isPointInOpenedPanel(location, size: pointerSize)

        let isOutside = status == .opened && isDraggingFiles && !inNotch && !inOpened
        if isOutside != letsFilesThrough { letsFilesThrough = isOutside }

        if inNotch, status != .opened, isDraggingFiles {
            openForFiles()
            return
        }
        // Opened only to receive a file, so it leaves with the pointer
        if status == .opened, openReason == .drag, !inNotch, !inOpened, NSEvent.pressedMouseButtons == 0 {
            isHovering = false
            notchClose()
            return
        }

        let newHovering = inNotch || inOpened

        // Only update if changed to prevent unnecessary re-renders
        guard newHovering != isHovering else { return }

        isHovering = newHovering

        // Cancel any pending hover timer
        hoverTimer?.cancel()
        hoverTimer = nil

        // Start hover timer to auto-expand after 1 second
        if isHovering && (status == .closed || status == .popping) {
            let workItem = DispatchWorkItem { [weak self] in
                guard let self = self, self.isHovering else { return }
                self.notchOpen(reason: .hover)
            }
            hoverTimer = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: workItem)
        }
    }

    private func handleMouseDown() {
        let location = NSEvent.mouseLocation

        switch status {
        case .opened:
            if geometry.isPointOutsidePanel(location, size: pointerSize) {
                notchClose()
                // Re-post the click so it reaches the window/app behind us
                repostClickAt(location)
            } else if geometry.notchScreenRect.contains(location) {
                // Clicking notch while opened - only close if NOT in chat mode
                if !isInChatMode {
                    notchClose()
                }
            }
        case .closed, .popping:
            if geometry.isPointInNotch(location) {
                notchOpen(reason: .click)
            }
        }
    }

    /// Re-posts a mouse click at the given screen location so it reaches windows behind us
    private func repostClickAt(_ location: CGPoint) {
        // Small delay to let the window's ignoresMouseEvents update
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            // Convert to CGEvent coordinate system (screen coordinates with Y from top-left)
            guard let screen = NSScreen.main else { return }
            let screenHeight = screen.frame.height
            let cgPoint = CGPoint(x: location.x, y: screenHeight - location.y)

            // Create and post mouse down event
            if let mouseDown = CGEvent(
                mouseEventSource: nil,
                mouseType: .leftMouseDown,
                mouseCursorPosition: cgPoint,
                mouseButton: .left
            ) {
                mouseDown.post(tap: .cghidEventTap)
            }

            // Create and post mouse up event
            if let mouseUp = CGEvent(
                mouseEventSource: nil,
                mouseType: .leftMouseUp,
                mouseCursorPosition: cgPoint,
                mouseButton: .left
            ) {
                mouseUp.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: - Actions

    func notchOpen(reason: NotchOpenReason = .unknown) {
        openReason = reason
        status = .opened

        // Don't restore chat on notification - show the agents instead
        if reason == .notification {
            currentChatSession = nil
            contentType = .tab(NotchTab.agentsId)
            return
        }

        // Restore chat session if we had one open before
        if let chatSession = currentChatSession {
            // Avoid unnecessary updates if already showing this chat
            if case .chat(let current) = contentType, current.sessionId == chatSession.sessionId {
                return
            }
            contentType = .chat(chatSession)
        }
    }

    /// Shows the tray for a file being dragged. The tab the user chose stays
    /// the one for the next opening.
    func openForFiles() {
        guard let tray = layout.trayTab else { return }
        hoverTimer?.cancel()
        if status != .opened { notchOpen(reason: .drag) }
        contentType = .tab(tray)
    }

    func notchClose() {
        // Save chat session before closing if in chat mode
        if case .chat(let session) = contentType {
            currentChatSession = session
        }
        status = .closed
        letsFilesThrough = false
        contentType = .tab(layout.resolve(lastTab))
    }

    /// Tab chosen by the user, shown again on the next opening
    private var lastTab: String?

    func select(tab id: String) {
        lastTab = id
        contentType = .tab(id)
    }

    func showCustomize() {
        contentType = .customize
    }

    func notchPop() {
        guard status == .closed else { return }
        status = .popping
    }

    func notchUnpop() {
        guard status == .popping else { return }
        status = .closed
    }

    func toggleMenu() {
        contentType = contentType == .menu ? .tab(layout.resolve(lastTab)) : .menu
    }

    func showChat(for session: SessionState) {
        // Avoid unnecessary updates if already showing this chat
        if case .chat(let current) = contentType, current.sessionId == session.sessionId {
            return
        }
        contentType = .chat(session)
    }

    /// Go back to instances list and clear saved chat state
    func exitChat() {
        currentChatSession = nil
        contentType = .tab(NotchTab.agentsId)
    }

    /// Perform boot animation: expand briefly then collapse
    func performBootAnimation() {
        notchOpen(reason: .boot)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self, self.openReason == .boot else { return }
            self.notchClose()
        }
    }
}
