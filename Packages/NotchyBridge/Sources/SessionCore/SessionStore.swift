import Foundation
import NotchyShared

/// État des sessions Claude Code et des demandes de permission en attente.
/// Thread-safe. Les événements sont émis hors verrou, dans l'ordre des mutations.
public final class SessionStore: @unchecked Sendable {
    private let lock = NSLock()
    private var byId: [String: Session] = [:]
    private var pending: [String: PendingPermission] = [:]
    private var tickets: [String: PermissionTicket] = [:]
    private var questions: [String: PendingQuestion] = [:]
    private var questionTickets: [String: QuestionTicket] = [:]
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

    public func pendingQuestions() -> [PendingQuestion] {
        lock.lock(); defer { lock.unlock() }
        return questions.values.sorted { $0.requestedAt < $1.requestedAt }
    }

    // MARK: Événements de hook

    /// Session existante ou nouvelle, avec les champs communs du payload.
    private func touchLocked(_ p: HookPayload, provider: AgentProvider, pid: Int32?, at t: Date) -> Session {
        var s = byId[p.sessionId] ?? Session(id: p.sessionId, provider: provider, cwd: p.cwd, state: .idle, startedAt: t, lastActivity: t)
        s.provider = provider
        if let c = p.cwd { s.cwd = c }
        if let tp = p.transcriptPath { s.transcriptPath = tp }
        if let pid { s.hookParentPid = pid }
        if let ws = p.cmuxWorkspaceId, let surface = p.cmuxSurfaceId { s.cmuxWorkspaceId = ws; s.cmuxSurfaceId = surface }
        s.lastActivity = t
        return s
    }

    /// Applique un événement de hook. Crée la session à la volée (hooks installés en cours de route).
    public func apply(_ p: HookPayload, hookParentPid: Int32? = nil, provider: AgentProvider = .claude) {
        var events: [StoreEvent] = []
        lock.lock()
        let t = now()
        var s = touchLocked(p, provider: provider, pid: hookParentPid, at: t)

        var remove = false
        var finished = false
        var inputNeeded = false
        switch p.event {
        case .sessionStart:
            s.state = .idle
            s.currentTool = nil
        case .userPromptSubmit:
            events += cancelPendingLocked(session: s.id)
            s.state = .working
            s.lastUserPrompt = p.prompt
            s.currentTool = nil
            s.lastMessage = nil  // l'ancien message (notification, fin de tour) n'est plus d'actualité
        case .preToolUse:
            // Un hook « * » non bloquant arrive en parallèle du hook de question : ne pas écraser l'attente.
            if !hasPendingLocked(session: s.id) {
                s.state = .working
                s.currentTool = p.toolName
                // « Claude needs your permission » : périmé dès que Claude reprend.
                if s.lastMessageIsNotification { s.lastMessage = nil; s.lastMessageIsNotification = false }
            }
            if provider == .codex, p.isCodexUserInputTool {
                s.state = .waitingInput
                inputNeeded = true
            }
        case .postToolUse:
            // L'outil a tourné : la demande a été traitée ailleurs (terminal). On retire sa carte.
            events += cancelHandledElsewhereLocked(p, session: s.id)
            if !hasPendingLocked(session: s.id) { s.state = .working; s.currentTool = nil }
        case .permissionRequest:
            break  // géré par beginPermission quand une réponse est attendue
        case .notification:
            if let m = p.message { s.lastMessage = m; s.lastMessageIsNotification = true }
            if p.notificationType == "idle_prompt", !hasPendingLocked(session: s.id) { s.state = .waitingInput }
        case .stop:
            events += cancelPendingLocked(session: s.id)
            s.state = .idle
            s.currentTool = nil
            if let m = p.lastAssistantMessage { s.lastMessage = m; s.lastMessageIsNotification = false }
            finished = true
        case .sessionEnd:
            events += cancelPendingLocked(session: s.id)
            remove = true
        case .interrupt:
            events += cancelPendingLocked(session: s.id)
            s.state = .idle
            s.currentTool = nil
        case .subagentStop, .preCompact, .postCompact, .subagentStart, .none:
            break
        }

        if remove {
            byId[s.id] = nil
            events.append(.sessionEnded(s.id))
        } else {
            byId[s.id] = s
            events.append(.sessionUpdated(s))
            if finished { events.append(.sessionFinished(s)) }
            if inputNeeded { events.append(.inputNeeded(s)) }
        }
        let h = handler
        lock.unlock()
        events.forEach { h?($0) }
    }

    // MARK: Permissions

    /// Enregistre une demande de permission et rend le ticket à attendre.
    public func beginPermission(_ p: HookPayload, hookParentPid: Int32? = nil, provider: AgentProvider = .claude) -> PermissionTicket {
        lock.lock()
        let t = now()
        var s = touchLocked(p, provider: provider, pid: hookParentPid, at: t)
        s.state = .waitingPermission
        s.currentTool = p.toolName
        byId[s.id] = s

        let req = PendingPermission(id: UUID().uuidString, sessionId: s.id, provider: provider, toolName: p.toolName,
                                    toolInput: p.toolInput, cwd: p.cwd ?? s.cwd, requestedAt: t, toolUseId: p.toolUseId)
        pending[req.id] = req
        let ticket = PermissionTicket(id: req.id, cancelled: .cancelled)
        tickets[req.id] = ticket
        let h = handler
        lock.unlock()
        h?(.sessionUpdated(s))
        h?(.permissionRequested(req))
        return ticket
    }

    /// Enregistre une question AskUserQuestion. `nil` si le payload ne contient aucune question lisible
    /// (le hook ne doit alors rien répondre).
    public func beginQuestion(_ p: HookPayload, hookParentPid: Int32? = nil, provider: AgentProvider = .claude) -> QuestionTicket? {
        guard let items = PendingQuestion.parse(p.toolInput) else { return nil }
        lock.lock()
        let t = now()
        var s = touchLocked(p, provider: provider, pid: hookParentPid, at: t)
        s.state = .waitingInput
        s.currentTool = p.toolName
        byId[s.id] = s
        let q = PendingQuestion(id: UUID().uuidString, sessionId: s.id, provider: provider, cwd: p.cwd ?? s.cwd,
                                questions: items, requestedAt: t, toolUseId: p.toolUseId)
        questions[q.id] = q
        let ticket = QuestionTicket(id: q.id, cancelled: .cancelled)
        questionTickets[q.id] = ticket
        let h = handler
        lock.unlock()
        h?(.sessionUpdated(s))
        h?(.questionRequested(q))
        return ticket
    }

    /// Envoie les réponses. `false` si la question n'existe plus.
    @discardableResult
    public func answer(questionId: String, answers: [String: String]) -> Bool {
        lock.lock()
        guard let q = questions.removeValue(forKey: questionId), let ticket = questionTickets.removeValue(forKey: questionId) else {
            lock.unlock(); return false
        }
        var events = settleLocked(session: q.sessionId)
        events.append(.questionResolved(requestId: questionId, answered: true))
        let h = handler
        lock.unlock()
        ticket.complete(.answered(answers))
        events.forEach { h?($0) }
        return true
    }

    /// Abandonne la question : Claude Code la posera dans le terminal.
    @discardableResult
    public func cancelQuestion(questionId: String) -> Bool {
        lock.lock()
        guard questions[questionId] != nil else { lock.unlock(); return false }
        let events = cancelQuestionLocked(questionId: questionId)
        let h = handler
        lock.unlock()
        events.forEach { h?($0) }
        return true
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
        for id in Array(questions.keys) { events += cancelQuestionLocked(questionId: id) }
        let h = handler
        lock.unlock()
        events.forEach { h?($0) }
    }

    // MARK: Interne (verrou tenu)

    /// Demandes de cette session que le PostToolUse `p` vient de régler : même `tool_use_id` si connu,
    /// sinon même outil.
    private func cancelHandledElsewhereLocked(_ p: HookPayload, session id: String) -> [StoreEvent] {
        func matches(_ toolUseId: String?, _ toolName: String?) -> Bool {
            if let a = p.toolUseId, let b = toolUseId { return a == b }
            return toolName != nil && toolName == p.toolName
        }
        let perms = pending.values.filter { $0.sessionId == id && matches($0.toolUseId, $0.toolName) }
        let qs = p.isAskUserQuestion
            ? questions.values.filter { $0.sessionId == id && matches($0.toolUseId, "AskUserQuestion") } : []
        return perms.flatMap { cancelLocked(requestId: $0.id) } + qs.flatMap { cancelQuestionLocked(questionId: $0.id) }
    }

    private func hasPendingLocked(session id: String) -> Bool {
        pending.values.contains { $0.sessionId == id } || questions.values.contains { $0.sessionId == id }
    }

    private func cancelPendingLocked(session id: String) -> [StoreEvent] {
        pending.values.filter { $0.sessionId == id }.flatMap { cancelLocked(requestId: $0.id) }
            + questions.values.filter { $0.sessionId == id }.flatMap { cancelQuestionLocked(questionId: $0.id) }
    }

    /// Ramène la session à `working` quand plus rien ne l'attend.
    private func settleLocked(session id: String) -> [StoreEvent] {
        guard var s = byId[id], s.state == .waitingPermission || s.state == .waitingInput, !hasPendingLocked(session: id)
        else { return [] }
        s.state = .working
        s.lastActivity = now()
        byId[id] = s
        return [.sessionUpdated(s)]
    }

    private func cancelQuestionLocked(questionId: String) -> [StoreEvent] {
        guard let q = questions.removeValue(forKey: questionId) else { return [] }
        questionTickets.removeValue(forKey: questionId)?.complete(.cancelled)
        return settleLocked(session: q.sessionId) + [.questionResolved(requestId: questionId, answered: false)]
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
