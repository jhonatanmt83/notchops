//
//  ClaudeSessionMonitor.swift
//  ClaudeIsland
//
//  MainActor wrapper around SessionStore for UI binding.
//  Publishes SessionState arrays for SwiftUI observation.
//

import AppKit
import Combine
import Foundation

@MainActor
class ClaudeSessionMonitor: ObservableObject {
    @Published var instances: [SessionState] = []
    @Published var pendingInstances: [SessionState] = []

    private var cancellables = Set<AnyCancellable>()

    init() {
        SessionStore.shared.sessionsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sessions in
                self?.updateFromSessions(sessions)
            }
            .store(in: &cancellables)

        InterruptWatcherManager.shared.delegate = self
    }

    // MARK: - Monitoring Lifecycle

    func startMonitoring() {
        // Start periodic status rechecking
        Task {
            await SessionStore.shared.startPeriodicStatusCheck()
        }

        // One consumer keeps hook events in arrival order. A Task per event gives
        // no ordering guarantee, so a Stop could be applied before an older event.
        let (events, continuation) = AsyncStream.makeStream(of: HookEvent.self)
        Task {
            for await event in events {
                await SessionStore.shared.process(.hookReceived(event))
            }
        }

        HookSocketServer.shared.start(
            onEvent: { event in
                continuation.yield(event)

                if event.sessionPhase == .processing {
                    Task { @MainActor in
                        InterruptWatcherManager.shared.startWatching(
                            sessionId: event.sessionId,
                            cwd: event.cwd
                        )
                    }
                }

                if event.status == "ended" {
                    Task { @MainActor in
                        InterruptWatcherManager.shared.stopWatching(sessionId: event.sessionId)
                    }
                }

                if event.event == "Stop" {
                    HookSocketServer.shared.cancelPendingPermissions(sessionId: event.sessionId)
                }

                if event.event == "PostToolUse", let toolUseId = event.toolUseId {
                    HookSocketServer.shared.cancelPendingPermission(toolUseId: toolUseId)
                }
            },
            onPermissionFailure: { sessionId, toolUseId in
                Task {
                    await SessionStore.shared.process(
                        .permissionSocketFailed(sessionId: sessionId, toolUseId: toolUseId)
                    )
                }
            }
        )
    }

    func stopMonitoring() {
        HookSocketServer.shared.stop()
        Task {
            await SessionStore.shared.stopPeriodicStatusCheck()
        }
    }

    // MARK: - Permission Handling

    /// Replies go to the request the user saw. Another one may have taken its place
    /// between drawing the card and the click, and must not inherit the answer.
    ///
    /// - Parameters:
    ///   - toolUseId: the request shown on the card
    ///   - always: also apply the rule Claude Code suggested for this request
    ///   - answers: question text -> answer, when the request is AskUserQuestion
    func approvePermission(sessionId: String, toolUseId: String, always: Bool = false, answers: [String: String]? = nil) {
        Task {
            guard await SessionStore.shared.isWaiting(sessionId: sessionId, toolUseId: toolUseId) else { return }

            HookSocketServer.shared.respondToPermission(
                toolUseId: toolUseId,
                response: HookResponse(
                    decision: "allow", reason: nil, always: always ? true : nil, answers: answers
                )
            )

            await SessionStore.shared.process(
                .permissionApproved(sessionId: sessionId, toolUseId: toolUseId)
            )
        }
    }

    func denyPermission(sessionId: String, toolUseId: String, reason: String?) {
        Task {
            guard await SessionStore.shared.isWaiting(sessionId: sessionId, toolUseId: toolUseId) else { return }

            HookSocketServer.shared.respondToPermission(
                toolUseId: toolUseId,
                response: HookResponse(decision: "deny", reason: reason)
            )

            await SessionStore.shared.process(
                .permissionDenied(sessionId: sessionId, toolUseId: toolUseId, reason: reason)
            )
        }
    }

    /// Archive (remove) a session from the instances list
    func archiveSession(sessionId: String) {
        Task {
            await SessionStore.shared.process(.sessionEnded(sessionId: sessionId))
        }
    }

    // MARK: - State Update

    private func updateFromSessions(_ sessions: [SessionState]) {
        instances = sessions
        pendingInstances = sessions.filter { $0.needsAttention }
    }

    // MARK: - History Loading (for UI)

    /// Request history load for a session
    func loadHistory(sessionId: String, cwd: String) {
        Task {
            await SessionStore.shared.process(.loadHistory(sessionId: sessionId, cwd: cwd))
        }
    }
}

// MARK: - Interrupt Watcher Delegate

extension ClaudeSessionMonitor: JSONLInterruptWatcherDelegate {
    nonisolated func didDetectInterrupt(sessionId: String) {
        Task {
            await SessionStore.shared.process(.interruptDetected(sessionId: sessionId))
        }

        Task { @MainActor in
            InterruptWatcherManager.shared.stopWatching(sessionId: sessionId)
        }
    }
}
