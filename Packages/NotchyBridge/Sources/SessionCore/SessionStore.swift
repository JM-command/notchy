import Foundation
import NotchyShared

/// État des sessions Claude Code et des demandes de permission en attente.
/// Thread-safe. Les événements sont émis hors verrou, dans l'ordre des mutations.
public final class SessionStore: @unchecked Sendable {
    private let lock = NSLock()
    private var byId: [String: Session] = [:]
    private var pending: [String: PendingPermission] = [:]
    private var tickets: [String: PermissionTicket] = [:]
    private var handler: (@Sendable (StoreEvent) -> Void)?
    private let now: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { Date() }) { self.now = now }

    public func setEventHandler(_ h: (@Sendable (StoreEvent) -> Void)?) {
        lock.lock(); handler = h; lock.unlock()
    }

    // MARK: Lecture

    public func sessions() -> [Session] {
        lock.lock(); defer { lock.unlock() }
        return byId.values.sorted { $0.lastActivity > $1.lastActivity }
    }

    public func session(id: String) -> Session? {
        lock.lock(); defer { lock.unlock() }
        return byId[id]
    }

    public func pendingPermissions() -> [PendingPermission] {
        lock.lock(); defer { lock.unlock() }
        return pending.values.sorted { $0.requestedAt < $1.requestedAt }
    }

    // MARK: Événements de hook

    /// Applique un événement de hook. Crée la session à la volée (hooks installés en cours de route).
    public func apply(_ p: HookPayload, hookParentPid: Int32? = nil) {
        var events: [StoreEvent] = []
        lock.lock()
        let t = now()
        var s = byId[p.sessionId] ?? Session(id: p.sessionId, cwd: p.cwd, state: .idle, startedAt: t, lastActivity: t)
        if let c = p.cwd { s.cwd = c }
        if let tp = p.transcriptPath { s.transcriptPath = tp }
        if let pid = hookParentPid { s.hookParentPid = pid }
        s.lastActivity = t

        var remove = false
        var finished = false
        switch p.event {
        case .sessionStart:
            s.state = .idle
            s.currentTool = nil
        case .userPromptSubmit:
            events += cancelPendingLocked(session: s.id)
            s.state = .working
            s.lastUserPrompt = p.prompt
            s.currentTool = nil
        case .preToolUse:
            s.state = .working
            s.currentTool = p.toolName
        case .postToolUse:
            s.state = .working
            s.currentTool = nil
        case .permissionRequest:
            break  // géré par beginPermission quand une réponse est attendue
        case .notification:
            if let m = p.message { s.lastMessage = m }
            if p.notificationType == "idle_prompt", !hasPendingLocked(session: s.id) { s.state = .waitingInput }
        case .stop:
            events += cancelPendingLocked(session: s.id)
            s.state = .idle
            s.currentTool = nil
            if let m = p.lastAssistantMessage { s.lastMessage = m }
            finished = true
        case .sessionEnd:
            events += cancelPendingLocked(session: s.id)
            remove = true
        case .subagentStop, .preCompact, .none:
            break
        }

        if remove {
            byId[s.id] = nil
            events.append(.sessionEnded(s.id))
        } else {
            byId[s.id] = s
            events.append(.sessionUpdated(s))
            if finished { events.append(.sessionFinished(s)) }
        }
        let h = handler
        lock.unlock()
        events.forEach { h?($0) }
    }

    // MARK: Permissions

    /// Enregistre une demande de permission et rend le ticket à attendre.
    public func beginPermission(_ p: HookPayload, hookParentPid: Int32? = nil) -> PermissionTicket {
        lock.lock()
        let t = now()
        var s = byId[p.sessionId] ?? Session(id: p.sessionId, cwd: p.cwd, state: .idle, startedAt: t, lastActivity: t)
        if let c = p.cwd { s.cwd = c }
        if let tp = p.transcriptPath { s.transcriptPath = tp }
        if let pid = hookParentPid { s.hookParentPid = pid }
        s.state = .waitingPermission
        s.currentTool = p.toolName
        s.lastActivity = t
        byId[s.id] = s

        let req = PendingPermission(id: UUID().uuidString, sessionId: s.id, toolName: p.toolName,
                                    toolInput: p.toolInput, cwd: p.cwd ?? s.cwd, requestedAt: t)
        pending[req.id] = req
        let ticket = PermissionTicket(id: req.id)
        tickets[req.id] = ticket
        let h = handler
        lock.unlock()
        h?(.sessionUpdated(s))
        h?(.permissionRequested(req))
        return ticket
    }

    /// Approuve ou refuse. `false` si la demande n'existe plus (déjà traitée, annulée).
    @discardableResult
    public func resolve(requestId: String, decision: PermissionDecision) -> Bool {
        lock.lock()
        guard let req = pending.removeValue(forKey: requestId), let ticket = tickets.removeValue(forKey: requestId) else {
            lock.unlock(); return false
        }
        var events: [StoreEvent] = []
        if var s = byId[req.sessionId] {
            s.state = hasPendingLocked(session: s.id) ? .waitingPermission : .working
            s.lastActivity = now()
            byId[s.id] = s
            events.append(.sessionUpdated(s))
        }
        events.append(.permissionResolved(requestId: requestId,
                                          resolution: decision.behavior == .allow ? .allowed : .denied))
        let h = handler
        lock.unlock()
        ticket.complete(.decided(decision))
        events.forEach { h?($0) }
        return true
    }

    @discardableResult
    public func cancel(requestId: String) -> Bool {
        lock.lock()
        guard pending[requestId] != nil else { lock.unlock(); return false }
        let events = cancelLocked(requestId: requestId)
        let h = handler
        lock.unlock()
        events.forEach { h?($0) }
        return true
    }

    public func cancelAll() {
        lock.lock()
        var events: [StoreEvent] = []
        for id in Array(pending.keys) { events += cancelLocked(requestId: id) }
        let h = handler
        lock.unlock()
        events.forEach { h?($0) }
    }

    // MARK: Interne (verrou tenu)

    private func hasPendingLocked(session id: String) -> Bool {
        pending.values.contains { $0.sessionId == id }
    }

    private func cancelPendingLocked(session id: String) -> [StoreEvent] {
        pending.values.filter { $0.sessionId == id }.flatMap { cancelLocked(requestId: $0.id) }
    }

    /// Retire la demande, réveille le ticket, et ramène la session hors de `waitingPermission`.
    private func cancelLocked(requestId: String) -> [StoreEvent] {
        guard let req = pending.removeValue(forKey: requestId) else { return [] }
        tickets.removeValue(forKey: requestId)?.complete(.cancelled)
        var events: [StoreEvent] = []
        if var s = byId[req.sessionId], s.state == .waitingPermission, !hasPendingLocked(session: s.id) {
            s.state = .working
            byId[s.id] = s
            events.append(.sessionUpdated(s))
        }
        events.append(.permissionResolved(requestId: requestId, resolution: .cancelled))
        return events
    }
}
