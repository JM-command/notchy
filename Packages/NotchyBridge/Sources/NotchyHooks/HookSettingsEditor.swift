import Foundation

public enum HookInstallError: Error, Equatable, CustomStringConvertible {
    case invalidSettings(String)

    public var description: String {
        switch self {
        case .invalidSettings(let m): return "settings.json invalide : \(m). Rien n'a été écrit."
        }
    }
}

public enum HookChangeKind: String, Equatable, Sendable { case added, updated, unchanged, removed }

public struct HookChange: Equatable, Sendable {
    public var event: String
    public var kind: HookChangeKind
}

/// Fusion pure (sans fichier) des hooks Notchy dans un dictionnaire `settings.json`.
/// Nos entrées sont reconnues par l'exécutable `notchy-bridge` ; tout le reste est laissé intact.
public enum HookSettingsEditor {
    public static let bridgeExecutableName = "notchy-bridge"

    public struct EventSpec: Sendable, Equatable {
        public let name: String
        public let matcher: String?
        public let timeout: Int
        /// Libellé affiché (et clé unique) : `PreToolUse (AskUserQuestion)`.
        public var label: String { matcher.map { m in m == "*" ? name : "\(name) (\(m))" } ?? name }
    }

    /// Délai du hook bloquant > attente du bridge (110 s).
    static let blockingTimeout = 130

    /// Événements Claude Code écoutés. PermissionRequest et la question AskUserQuestion attendent une réponse.
    public static let events: [EventSpec] = [
        .init(name: "SessionStart", matcher: nil, timeout: 5),
        .init(name: "SessionEnd", matcher: nil, timeout: 5),
        .init(name: "UserPromptSubmit", matcher: nil, timeout: 5),
        .init(name: "PreToolUse", matcher: "*", timeout: 5),
        .init(name: "PreToolUse", matcher: "AskUserQuestion", timeout: blockingTimeout),
        .init(name: "PostToolUse", matcher: "*", timeout: 5),
        .init(name: "PermissionRequest", matcher: "*", timeout: blockingTimeout),
        .init(name: "Notification", matcher: "*", timeout: 5),
        .init(name: "Stop", matcher: nil, timeout: 5),
        .init(name: "SubagentStop", matcher: nil, timeout: 5),
        .init(name: "PreCompact", matcher: "*", timeout: 5),
    ]

    /// Événements Codex (hooks.json). SessionEnd et Interrupt : 1 s par défaut, 3 s max selon la doc.
    /// Pas de Notification ; pas de réponse possible aux questions, donc pas de hook bloquant dédié.
    public static let codexEvents: [EventSpec] = [
        .init(name: "SessionStart", matcher: nil, timeout: 5),
        .init(name: "SessionEnd", matcher: nil, timeout: 3),
        .init(name: "UserPromptSubmit", matcher: nil, timeout: 5),
        .init(name: "PreToolUse", matcher: "*", timeout: 5),
        .init(name: "PostToolUse", matcher: "*", timeout: 5),
        .init(name: "PermissionRequest", matcher: "*", timeout: blockingTimeout),
        .init(name: "Stop", matcher: nil, timeout: 5),
        .init(name: "Interrupt", matcher: nil, timeout: 3),
    ]

    /// Commande complète pour un chemin de bridge (guillemets si le chemin contient des espaces).
    public static func command(forBridge path: String, source: String = "claude") -> String {
        let needsQuote = path.contains { " \t'\"\\$`".contains($0) }
        let quoted = needsQuote ? "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'" : path
        return quoted + " --source \(source)"
    }

    /// Vrai si la commande lance `notchy-bridge` (premier mot, guillemets simples ou doubles acceptés).
    public static func isNotchyCommand(_ command: String) -> Bool {
        let s = command.trimmingCharacters(in: .whitespaces)
        var first = ""
        if let q = s.first, q == "'" || q == "\"" {
            first = String(s.dropFirst().prefix { $0 != q })
        } else {
            first = String(s.prefix { !$0.isWhitespace })
        }
        return (first as NSString).lastPathComponent == bridgeExecutableName
    }

    private static func isNotchyHandler(_ h: Any) -> Bool {
        guard let d = h as? [String: Any], let c = d["command"] as? String else { return false }
        return isNotchyCommand(c)
    }

    // MARK: Installation

    @discardableResult
    public static func install(into root: inout [String: Any], command: String,
                               specs: [EventSpec] = HookSettingsEditor.events) throws -> [HookChange] {
        var hooks = try hooksDictionary(root)
        var changes: [HookChange] = []

        for spec in specs {
            var groups = try groupsArray(hooks[spec.name], event: spec.name)
            var found = false
            var kind = HookChangeKind.unchanged
            var emptiedByUs: [Int] = []

            for gi in groups.indices {
                guard var handlers = groups[gi]["hooks"] as? [Any] else { continue }
                let sameMatcher = (groups[gi]["matcher"] as? String) == spec.matcher
                // Entrée Notchy dans un groupe dont le matcher n'est plus voulu pour cet événement : retirée.
                let wanted = specs.contains { $0.name == spec.name && $0.matcher == (groups[gi]["matcher"] as? String) }
                let before = handlers.count
                var hi = 0
                while hi < handlers.count {
                    guard isNotchyHandler(handlers[hi]) else { hi += 1; continue }
                    if !sameMatcher {
                        if !wanted { handlers.remove(at: hi); kind = .updated; continue }
                        hi += 1; continue
                    }
                    if found { handlers.remove(at: hi); kind = .updated; continue }  // doublon
                    found = true
                    var h = handlers[hi] as! [String: Any]
                    if (h["command"] as? String) != command || (h["timeout"] as? Int) != spec.timeout || (h["type"] as? String) != "command" {
                        h["type"] = "command"
                        h["command"] = command
                        h["timeout"] = spec.timeout
                        handlers[hi] = h
                        kind = .updated
                    }
                    hi += 1
                }
                groups[gi]["hooks"] = handlers
                if handlers.isEmpty, before > 0 { emptiedByUs.append(gi) }
            }
            // Groupes vidés par notre faute seulement : ceux de l'utilisateur ne sont jamais touchés.
            for gi in emptiedByUs.reversed() { groups.remove(at: gi) }

            if !found {
                var group: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": spec.timeout] as [String: Any]]]
                if let m = spec.matcher { group["matcher"] = m }
                groups.append(group)
                kind = .added
            }
            hooks[spec.name] = groups
            changes.append(HookChange(event: spec.label, kind: kind))
        }
        root["hooks"] = hooks
        return changes
    }

    // MARK: Désinstallation

    @discardableResult
    public static func uninstall(from root: inout [String: Any]) throws -> [HookChange] {
        var hooks = try hooksDictionary(root)
        var changes: [HookChange] = []

        for name in hooks.keys.sorted() {
            var groups = try groupsArray(hooks[name], event: name)
            var removed = false
            var kept: [[String: Any]] = []
            for var g in groups {
                if let handlers = g["hooks"] as? [Any] {
                    let remaining = handlers.filter { !isNotchyHandler($0) }
                    if remaining.count != handlers.count {
                        removed = true
                        if remaining.isEmpty { continue }  // groupe devenu vide par notre faute : on le retire
                        g["hooks"] = remaining
                    }
                }
                kept.append(g)
            }
            groups = kept
            if removed {
                changes.append(HookChange(event: name, kind: .removed))
                hooks[name] = groups.isEmpty ? nil : groups
            }
        }
        if changes.isEmpty { return [] }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        return changes
    }

    // MARK: Aides

    private static func hooksDictionary(_ root: [String: Any]) throws -> [String: Any] {
        guard let h = root["hooks"] else { return [:] }
        guard let d = h as? [String: Any] else { throw HookInstallError.invalidSettings("\"hooks\" n'est pas un objet") }
        return d
    }

    private static func groupsArray(_ v: Any?, event: String) throws -> [[String: Any]] {
        guard let v else { return [] }
        guard let a = v as? [[String: Any]] else {
            throw HookInstallError.invalidSettings("hooks.\(event) n'est pas une liste de groupes")
        }
        return a
    }
}
