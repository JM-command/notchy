import Foundation

public enum NotchyPaths {
    public static let socketEnvVar = "NOTCHY_SOCKET"

    /// ~/Library/Application Support/Notchy/run/notchy.sock (dossier 0700, socket 0600).
    public static func socketPath(environment: [String: String] = ProcessInfo.processInfo.environment) -> String {
        if let p = environment[socketEnvVar], !p.isEmpty { return p }
        return NSString(string: "~/Library/Application Support/Notchy/run/notchy.sock").expandingTildeInPath
    }
}
