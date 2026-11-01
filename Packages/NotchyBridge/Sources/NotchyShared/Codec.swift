import Foundation

/// Encodage JSON sur une ligne (délimiteur \n), clés triées pour des sorties déterministes.
public enum NotchyCodec {
    public static func encodeLine<T: Encodable>(_ value: T) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var data = try enc.encode(value)
        data.append(0x0A)
        return data
    }

    public static func decode<T: Decodable>(_ type: T.Type, from line: Data) throws -> T {
        try JSONDecoder().decode(type, from: line)
    }
}

/// Sortie du hook PermissionRequest au format documenté par Claude Code.
public enum HookOutput {
    /// `nil` : ne rien écrire, Claude Code garde son comportement normal.
    public static func permissionOutput(for response: Response, provider: AgentProvider = .claude) -> Data? {
        guard let d = response.decision else { return nil }
        var decision: [String: JSONValue] = ["behavior": .string(d.behavior.rawValue)]
        if d.behavior == .deny {
            if let m = d.message, !m.isEmpty { decision["message"] = .string(m) }
            // Codex : `interrupt` fait échouer la décision (doc des hooks), jamais envoyé.
            if d.interrupt, provider == .claude { decision["interrupt"] = .bool(true) }
        }
        let out: JSONValue = .object([
            "hookSpecificOutput": .object([
                "hookEventName": .string("PermissionRequest"),
                "decision": .object(decision),
            ])
        ])
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? enc.encode(out)
    }

    /// Réponse à AskUserQuestion (PreToolUse) : la doc Claude Code demande de renvoyer `questions`
    /// intact avec `answers` dans `updatedInput` (« allow » seul ne suffit pas).
    /// `nil` : pas de réponse, Claude Code pose sa question normalement.
    public static func questionOutput(for response: Response, toolInput: JSONValue?) -> Data? {
        guard let answers = response.answers, !answers.isEmpty, case .object(var input)? = toolInput else { return nil }
        input["answers"] = .object(answers.mapValues { .string($0) })
        let out: JSONValue = .object([
            "hookSpecificOutput": .object([
                "hookEventName": .string("PreToolUse"),
                "permissionDecision": .string("allow"),
                "updatedInput": .object(input),
            ])
        ])
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? enc.encode(out)
    }
}
