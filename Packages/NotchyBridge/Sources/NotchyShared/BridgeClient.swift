import Foundation

/// Logique du bridge, séparée du `main` pour être testable.
/// Règle d'or : ne jamais bloquer ni faire échouer Claude Code. Toute erreur donne `nil`
/// (sortie neutre, exit 0).
public enum BridgeClient {
    public struct Options: Sendable {
        public var socketPath: String
        public var connectTimeout: TimeInterval
        /// Attente maximale d'une décision de l'utilisateur (PermissionRequest).
        public var decisionTimeout: TimeInterval
        public var parentPid: Int32?
        /// `claude` ou `codex` (option `--source` des hooks).
        public var source: String

        public init(source: String = "claude", socketPath: String = NotchyPaths.socketPath(), connectTimeout: TimeInterval = 0.3,
                    decisionTimeout: TimeInterval = 110, parentPid: Int32? = getppid()) {
            self.socketPath = socketPath
            self.connectTimeout = connectTimeout
            self.decisionTimeout = decisionTimeout
            self.parentPid = parentPid
            self.source = source
        }
    }

    /// Retourne les octets à écrire sur stdout, ou `nil` pour ne rien écrire.
    public static func run(stdin: Data, options: Options) -> Data? {
        guard !stdin.isEmpty, let payload = try? JSONDecoder().decode(JSONValue.self, from: stdin),
              case .object = payload else { return nil }

        let provider = AgentProvider(source: options.source)
        let expects = Envelope.needsResponse(HookPayload(json: payload), provider: provider)
        let envelope = Envelope(source: provider.rawValue, expectsResponse: expects,
                                hookParentPid: options.parentPid, payload: payload)

        guard let line = try? NotchyCodec.encodeLine(envelope),
              let fd = try? UnixSocket.connect(path: options.socketPath, timeout: options.connectTimeout)
        else { return nil }
        defer { close(fd) }

        guard (try? UnixSocket.writeAll(fd, line)) != nil, expects else { return nil }

        // EOF (Notchy fermée ou plantée), timeout ou réponse illisible : sortie neutre.
        guard let reply = try? UnixSocket.readLine(fd, maxBytes: 1 << 20, timeout: options.decisionTimeout),
              let response = try? NotchyCodec.decode(Response.self, from: reply)
        else { return nil }
        if HookPayload(json: payload).event == .permissionRequest {
            return HookOutput.permissionOutput(for: response, provider: provider)
        }
        return HookOutput.questionOutput(for: response, toolInput: payload["tool_input"])
    }
}
