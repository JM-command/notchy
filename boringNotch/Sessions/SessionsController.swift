//
//  SessionsController.swift
//  Notchy
//
//  Pont entre le SessionStore (SessionCore) et l'interface : serveur de socket des hooks,
//  sessions affichées, permissions en attente et flash de fin de session.
//

import Foundation
import NotchyShared
import SessionCore
import SwiftUI

@MainActor
final class SessionsController: ObservableObject {
    static let shared = SessionsController()

    static let flashDuration: TimeInterval = 2.5

    @Published private(set) var sessions: [Session] = []
    @Published private(set) var pending: [PendingPermission] = []
    @Published private(set) var flashSessionId: String?
    @Published private(set) var serverError: String?

    /// Appelé quand une permission arrive : l'AppDelegate ouvre la notch.
    var onPermissionRequested: (() -> Void)?

    private let store = SessionStore()
    private var server: HookSocketServer?
    private var flashTask: Task<Void, Never>?

    private init() {}

    func start() {
        guard server == nil else { return }
        store.setEventHandler { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        let server = HookSocketServer(store: store)
        do {
            try server.start()
            self.server = server
            serverError = nil
        } catch {
            serverError = "Socket des hooks indisponible : \(error)"
        }
    }

    func stop() {
        server?.stop()
        server = nil
        store.setEventHandler(nil)
    }

    func resolve(_ request: PendingPermission, allow: Bool) {
        let decision = allow
            ? PermissionDecision(behavior: .allow)
            : PermissionDecision(behavior: .deny, message: "Refusé depuis Notchy")
        store.resolve(requestId: request.id, decision: decision)
    }

    func session(id: String) -> Session? { sessions.first { $0.id == id } }

    private func handle(_ event: StoreEvent) {
        sessions = store.sessions()
        pending = store.pendingPermissions()
        switch event {
        case .permissionRequested:
            onPermissionRequested?()
        case .sessionFinished(let session):
            flash(session.id)
        default:
            break
        }
    }

    private func flash(_ id: String) {
        flashTask?.cancel()
        withAnimation(.smooth) { flashSessionId = id }
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.flashDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth) { self?.flashSessionId = nil }
        }
    }
}
