import Foundation

public enum AgentProvider: String, Codable, Equatable, Sendable, CaseIterable {
    case claude, codex

    public init(source: String?) { self = source == "codex" ? .codex : .claude }

    public var displayName: String { self == .codex ? "Codex" : "Claude" }
}

/// Message envoyé par le bridge à l'app (une ligne JSON terminée par \n).
public struct Envelope: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var source: String
    /// Vrai si le bridge attend une `Response` (PermissionRequest, ou AskUserQuestion côté Claude).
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
    public var provider: AgentProvider { AgentProvider(source: source) }

    /// Seuls ces événements bloquent le hook en attendant l'utilisateur.
    /// Codex n'a aucun mécanisme de réponse à une question : jamais de blocage pour elles.
    public static func needsResponse(_ hook: HookPayload, provider: AgentProvider) -> Bool {
        switch hook.event {
        // AskUserQuestion passe par le hook de question (PreToolUse) : pas de carte de permission en double.
        case .permissionRequest: return !(provider == .claude && hook.isAskUserQuestion)
        case .preToolUse: return provider == .claude && hook.isAskUserQuestion
        default: return false
        }
    }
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
    /// Réponses à AskUserQuestion : texte de la question -> libellé(s) choisi(s) (virgule si multiSelect).
    public var answers: [String: String]?

    public init(decision: PermissionDecision?, answers: [String: String]? = nil) {
        self.version = Envelope.currentVersion
        self.decision = decision
        self.answers = answers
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
    /// Codex uniquement.
    case interrupt = "Interrupt"
    case postCompact = "PostCompact"
    case subagentStart = "SubagentStart"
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
    public var isAskUserQuestion: Bool { toolName == "AskUserQuestion" }
    /// Outil de question de Codex (nom non confirmé par la doc des hooks) : notification seulement.
    public var isCodexUserInputTool: Bool { toolName == "request_user_input" }
    public var prompt: String? { str("prompt") }
    /// Ajouté par le bridge (pas par Claude) quand la session tourne dans cmux.
    public static let cmuxKey = "notchy_cmux"
    public var cmuxWorkspaceId: String? { raw[Self.cmuxKey]?["workspace"]?.stringValue }
    public var cmuxSurfaceId: String? { raw[Self.cmuxKey]?["surface"]?.stringValue }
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
