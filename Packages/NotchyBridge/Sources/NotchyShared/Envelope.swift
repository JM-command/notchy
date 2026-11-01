import Foundation

/// Message envoyé par le bridge à l'app (une ligne JSON terminée par \n).
public struct Envelope: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var source: String
    /// Vrai si le bridge attend une `Response` (PermissionRequest uniquement).
    public var expectsResponse: Bool
    /// PID du parent du bridge (shell du hook ou Claude Code). Non vérifié, indicatif.
    public var hookParentPid: Int32?
    /// JSON brut du hook, tel que reçu sur stdin.
    public var payload: JSONValue

    public init(source: String = "claude", expectsResponse: Bool, hookParentPid: Int32? = nil, payload: JSONValue) {
        self.version = Envelope.currentVersion
        self.source = source
        self.expectsResponse = expectsResponse
        self.hookParentPid = hookParentPid
        self.payload = payload
    }

    public var hook: HookPayload { HookPayload(json: payload) }
}

public struct PermissionDecision: Codable, Equatable, Sendable {
    public enum Behavior: String, Codable, Sendable { case allow, deny }
    public var behavior: Behavior
    /// Raison transmise à Claude (deny uniquement).
    public var message: String?
    /// Arrête Claude (deny uniquement).
    public var interrupt: Bool

    public init(behavior: Behavior, message: String? = nil, interrupt: Bool = false) {
        self.behavior = behavior
        self.message = message
        self.interrupt = interrupt
    }

    public static let allow = PermissionDecision(behavior: .allow)
    public static func deny(_ message: String? = nil, interrupt: Bool = false) -> PermissionDecision {
        PermissionDecision(behavior: .deny, message: message, interrupt: interrupt)
    }
}

/// Réponse de l'app. `decision == nil` : pas d'avis, Claude Code garde son comportement normal.
public struct Response: Codable, Equatable, Sendable {
    public var version: Int
    public var decision: PermissionDecision?

    public init(decision: PermissionDecision?) {
        self.version = Envelope.currentVersion
        self.decision = decision
    }
}

public enum HookEvent: String, Sendable, CaseIterable {
    case sessionStart = "SessionStart"
    case sessionEnd = "SessionEnd"
    case userPromptSubmit = "UserPromptSubmit"
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
    case permissionRequest = "PermissionRequest"
    case notification = "Notification"
    case stop = "Stop"
    case subagentStop = "SubagentStop"
    case preCompact = "PreCompact"
}

/// Vue typée du JSON d'un hook Claude Code. Tous les champs sont optionnels :
/// un champ absent ou renommé par une future version ne casse rien.
public struct HookPayload: Equatable, Sendable {
    public var raw: JSONValue
    public init(json: JSONValue) { self.raw = json }

    private func str(_ k: String) -> String? { raw[k]?.stringValue }

    public var sessionId: String { str("session_id") ?? "unknown" }
    public var eventName: String? { str("hook_event_name") }
    public var event: HookEvent? { eventName.flatMap(HookEvent.init(rawValue:)) }
    public var cwd: String? { str("cwd") }
    public var transcriptPath: String? { str("transcript_path") }
    public var permissionMode: String? { str("permission_mode") }
    public var toolName: String? { str("tool_name") }
    public var toolInput: JSONValue? { raw["tool_input"] }
    public var toolUseId: String? { str("tool_use_id") }
    public var prompt: String? { str("prompt") }
    public var message: String? { str("message") }
    public var notificationType: String? { str("notification_type") }
    public var lastAssistantMessage: String? { str("last_assistant_message") }
    /// SessionStart.source (startup, resume, clear, compact, fork).
    public var source: String? { str("source") }
    /// SessionEnd.reason (champ non vérifié dans la doc lue).
    public var reason: String? { str("reason") }
    /// PreCompact.trigger (champ non vérifié dans la doc lue).
    public var trigger: String? { str("trigger") }
}
