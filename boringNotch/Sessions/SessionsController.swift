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
    @Published private(set) var questions: [PendingQuestion] = []
    @Published private(set) var flashSessionId: String?
    /// Agent de la session qui vient de finir, pour l'icône de la barre fermée.
    @Published private(set) var flashProvider: AgentProvider?
    @Published private(set) var serverError: String?

    /// Appelé quand une permission arrive : l'AppDelegate ouvre la notch.
    var onPermissionRequested: (() -> Void)?
    /// Appelé après un clic réussi sur une session : l'AppDelegate ferme la notch.
    var onSessionFocused: (() -> Void)?

    private var store = SessionStore()
    private var server: HookSocketServer?
    private var flashTask: Task<Void, Never>?

    private init() {}

    func start() {
        guard server == nil else { return }
        #if DEBUG
        // Mode démo : jamais le socket réel, seulement un socket de test fourni par NOTCHY_SOCKET.
        if DemoMode.isOn, (ProcessInfo.processInfo.environment[NotchyPaths.socketEnvVar] ?? "").isEmpty {
            serverError = "Mode démo : NOTCHY_SOCKET requis"
            return
        }
        #endif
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
        // Sans hooks on ne voit plus les sessions finir : on repart de zéro, chacune revient à son prochain événement.
        store = SessionStore()
        sessions = []
        pending = []
        questions = []
    }

    func resolve(_ request: PendingPermission, allow: Bool) {
        let decision = allow
            ? PermissionDecision(behavior: .allow)
            : PermissionDecision(behavior: .deny, message: "Refusé depuis Notchy")
        store.resolve(requestId: request.id, decision: decision)
    }

    /// `answers` : texte de la question -> libellé(s) choisi(s), séparés par une virgule si multiSelect.
    func answer(_ question: PendingQuestion, answers: [String: String]) {
        store.answer(questionId: question.id, answers: answers)
    }

    /// Renvoie la question au terminal (Claude Code la posera lui-même) et y amène l'utilisateur.
    func dismiss(_ question: PendingQuestion) {
        let session = session(id: question.sessionId)
        store.cancelQuestion(questionId: question.id)
        if let session { focus(session) }
    }

    /// Une permission ou une question attend l'utilisateur : la notch ne se ferme pas à la sortie du pointeur.
    var hasPendingInteraction: Bool { !pending.isEmpty || !questions.isEmpty }

    /// Clic sur une session : active son terminal ou son app, puis ferme la notch.
    func focus(_ session: Session) {
        if SessionFocus.focus(session) { onSessionFocused?() }
    }

    func session(id: String) -> Session? { sessions.first { $0.id == id } }

    private func handle(_ event: StoreEvent) {
        sessions = store.sessions()
        pending = store.pendingPermissions()
        questions = store.pendingQuestions()
        switch event {
        case .permissionRequested, .questionRequested, .inputNeeded:
            onPermissionRequested?()
        case .sessionFinished(let session):
            flash(session.id, provider: session.provider)
        default:
            break
        }
    }

    private func flash(_ id: String, provider: AgentProvider) {
        flashTask?.cancel()
        withAnimation(.smooth) { flashSessionId = id; flashProvider = provider }
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.flashDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth) { self?.flashSessionId = nil; self?.flashProvider = nil }
        }
    }
}
