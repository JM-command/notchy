import Foundation
import NotchyShared

// Appelé par les hooks Claude Code. Ne doit jamais bloquer ni échouer : exit 0 dans tous les cas.
signal(SIGPIPE, SIG_IGN)

var options = BridgeClient.Options()
var args = Array(CommandLine.arguments.dropFirst())
while let a = args.first {
    args.removeFirst()
    switch a {
    case "--socket": if let v = args.first { options.socketPath = v; args.removeFirst() }
    case "--connect-timeout": if let v = args.first, let d = Double(v) { options.connectTimeout = d; args.removeFirst() }
    case "--wait-timeout": if let v = args.first, let d = Double(v) { options.decisionTimeout = d; args.removeFirst() }
    case "--source": if let v = args.first { options.source = v == "codex" ? "codex" : "claude"; args.removeFirst() }
    default: break  // toute option future
    }
}

let input = FileHandle.standardInput.readDataToEndOfFile()
if let out = BridgeClient.run(stdin: input, options: options) {
    FileHandle.standardOutput.write(out)
}
exit(0)
