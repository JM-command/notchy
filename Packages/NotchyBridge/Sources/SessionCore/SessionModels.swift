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
    public var cwd: String?
    public var state: SessionState
    public var lastMessage: String?
    public var lastUserPrompt: String?
    public var currentTool: String?
    public var transcriptPath: String?
    public var hookParentPid: Int32?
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
    public var toolName: String?
    public var toolInput: JSONValue?
    public var cwd: String?
    public var requestedAt: Date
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
}

public enum PermissionOutcome: Equatable, Sendable {
    case decided(PermissionDecision)
    case cancelled
}

/// Attente d'une décision côté serveur de socket.
public final class PermissionTicket: @unchecked Sendable {
    public let id: String
    private let cond = NSCondition()
    private var outcome: PermissionOutcome?

    init(id: String) { self.id = id }

    func complete(_ o: PermissionOutcome) {
        cond.lock()
        if outcome == nil { outcome = o }
        cond.broadcast()
        cond.unlock()
    }

    /// Bloque jusqu'à décision, annulation, timeout (-> `.cancelled`) ou `isAborted()`.
    public func wait(timeout: TimeInterval, pollInterval: TimeInterval = 0.2,
                     isAborted: () -> Bool = { false }) -> PermissionOutcome {
        let deadline = Date().addingTimeInterval(timeout)
        cond.lock()
        defer { cond.unlock() }
        while outcome == nil {
            if Date() >= deadline || isAborted() { return .cancelled }
            cond.wait(until: min(deadline, Date().addingTimeInterval(pollInterval)))
        }
        return outcome!
    }
}
