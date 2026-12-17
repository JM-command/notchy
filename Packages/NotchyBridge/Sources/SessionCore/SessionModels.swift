import Foundation
import NotchyShared

public enum SessionState: String, Equatable, Sendable {
    case idle
    case working
    case waitingPermission
    case waitingInput
}

public struct Session: Equatable, Sendable, Identifiable {
    public var id: String
    public var provider: AgentProvider = .claude
    public var cwd: String?
    public var state: SessionState
    public var lastMessage: String?
    public var lastMessageIsNotification = false
    public var lastUserPrompt: String?
    public var currentTool: String?
    public var transcriptPath: String?
    public var hookParentPid: Int32?
    /// Panneau cmux de la session (variables CMUX_* du hook), pour le focus au clic.
    public var cmuxWorkspaceId: String?
    public var cmuxSurfaceId: String?
    public var startedAt: Date
    public var lastActivity: Date

    public var projectName: String {
        guard let cwd, !cwd.isEmpty else { return "?" }
        return (cwd as NSString).lastPathComponent
    }
}

public struct PendingPermission: Equatable, Sendable, Identifiable {
    public var id: String
    public var sessionId: String
    public var provider: AgentProvider = .claude
    public var toolName: String?
    public var toolInput: JSONValue?
    public var cwd: String?
    public var requestedAt: Date
    /// `tool_use_id` du hook : relie la demande à son PostToolUse (réponse donnée dans le terminal).
    public var toolUseId: String? = nil
}

public struct QuestionOption: Equatable, Sendable {
    public var label: String
    public var description: String?
}

public struct QuestionItem: Equatable, Sendable {
    public var question: String
    public var header: String?
    public var options: [QuestionOption]
    public var multiSelect: Bool
}

/// Question interactive (AskUserQuestion) en attente de réponse.
public struct PendingQuestion: Equatable, Sendable, Identifiable {
    public var id: String
    public var sessionId: String
    public var provider: AgentProvider = .claude
    public var cwd: String?
    public var questions: [QuestionItem]
    public var requestedAt: Date
    public var toolUseId: String? = nil

    /// Extrait les questions de `tool_input` (format AskUserQuestion). `nil` si rien d'exploitable.
    static func parse(_ input: JSONValue?) -> [QuestionItem]? {
        guard case .array(let qs)? = input?["questions"] else { return nil }
        let items: [QuestionItem] = qs.compactMap { q in
            guard let text = q["question"]?.stringValue else { return nil }
            var options: [QuestionOption] = []
            if case .array(let os)? = q["options"] {
                options = os.compactMap { o in
                    guard let l = o["label"]?.stringValue else { return nil }
                    return QuestionOption(label: l, description: o["description"]?.stringValue)
                }
            }
            var multi = false
            if case .bool(let b)? = q["multiSelect"] { multi = b }
            return QuestionItem(question: text, header: q["header"]?.stringValue, options: options, multiSelect: multi)
        }
        return items.isEmpty ? nil : items
    }
}

public enum QuestionOutcome: Equatable, Sendable {
    case answered([String: String])
    case cancelled
}

public enum PermissionResolution: Equatable, Sendable {
    case allowed, denied
    /// Plus de réponse possible : bridge déconnecté, timeout, session terminée ou arrêt de Notchy.
    case cancelled
}

public enum StoreEvent: Equatable, Sendable {
    case sessionUpdated(Session)
    case sessionEnded(String)
    /// Fin de tour (hook Stop) : de quoi déclencher le flash discret.
    case sessionFinished(Session)
    case permissionRequested(PendingPermission)
    case permissionResolved(requestId: String, resolution: PermissionResolution)
    case questionRequested(PendingQuestion)
    /// `answered == false` : annulée ou renvoyée au terminal.
    case questionResolved(requestId: String, answered: Bool)
    /// Question non bloquante (Codex) : la notch s'ouvre, l'utilisateur répond dans le terminal.
    case inputNeeded(Session)
}

public enum PermissionOutcome: Equatable, Sendable {
    case decided(PermissionDecision)
    case cancelled
}

/// Attente d'une réponse côté serveur de socket.
public final class WaitTicket<Outcome: Sendable>: @unchecked Sendable {
    public let id: String
    private let cond = NSCondition()
    private var outcome: Outcome?
    private let cancelled: Outcome

    init(id: String, cancelled: Outcome) { self.id = id; self.cancelled = cancelled }

    func complete(_ o: Outcome) {
        cond.lock()
        if outcome == nil { outcome = o }
        cond.broadcast()
        cond.unlock()
    }

    /// Bloque jusqu'à réponse, annulation, timeout (-> `.cancelled`) ou `isAborted()`.
    public func wait(timeout: TimeInterval, pollInterval: TimeInterval = 0.2,
                     isAborted: () -> Bool = { false }) -> Outcome {
        let deadline = Date().addingTimeInterval(timeout)
        cond.lock()
        defer { cond.unlock() }
        while outcome == nil {
            if Date() >= deadline || isAborted() { return cancelled }
            cond.wait(until: min(deadline, Date().addingTimeInterval(pollInterval)))
        }
        return outcome!
    }
}

public typealias PermissionTicket = WaitTicket<PermissionOutcome>
public typealias QuestionTicket = WaitTicket<QuestionOutcome>
