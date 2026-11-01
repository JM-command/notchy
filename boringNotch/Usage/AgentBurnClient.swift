//
//  AgentBurnClient.swift
//  Notchy
//
//  Lance le CLI Agent Burn embarqué et décode son JSON.
//  Inspiré de CLIClient.swift d'Agent Burn (MIT), voir THIRD_PARTY_LICENSES.
//  Le CLI lit lui-même les identifiants locaux : Notchy ne les voit ni ne les journalise.
//

import Foundation

enum AgentBurnError: Error {
    case missing
    case failed(Int32)
    case timedOut
    case invalidOutput
}

enum AgentBurnClient {
    static let timeout: TimeInterval = 45
    static let maxOutputBytes = 16_000_000

    static func harness(_ agent: String) async throws -> HarnessReport {
        try await read(HarnessReport.self, arguments: ["harness", agent])
    }

    /// `--value` ajoute les fenêtres du compte Claude (5 h et hebdo) avec leur heure de reset.
    static func summary(_ period: String) async throws -> SummaryReport {
        try await read(SummaryReport.self, arguments: ["summary", period, "--value"])
    }

    static func executableURL() -> URL? {
        let fm = FileManager.default
        var candidates: [String] = []
        if let url = Bundle.main.url(forResource: "agent-burn", withExtension: nil) {
            candidates.append(url.path)
        }
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("Resources/agent-burn").path)
        }
        candidates.append("/Applications/Agent Burn.app/Contents/Resources/agent-burn")
        return candidates.first { fm.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    private static func read<T: Decodable & Sendable>(_ type: T.Type, arguments: [String]) async throws -> T {
        guard let executable = executableURL() else { throw AgentBurnError.missing }
        let process = Process()
        return try await withTaskCancellationHandler {
            try await Task.detached(priority: .utility) {
                let data = try run(process, executable: executable, arguments: arguments + ["--json", "--no-color"])
                do { return try JSONDecoder().decode(type, from: data) } catch { throw AgentBurnError.invalidOutput }
            }.value
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    private static func run(_ process: Process, executable: URL, arguments: [String]) throws -> Data {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let output = directory.appendingPathComponent("output.json")
        FileManager.default.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }

        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardOutput = handle
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.2)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            throw AgentBurnError.timedOut
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw AgentBurnError.failed(process.terminationStatus) }
        let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= maxOutputBytes else { throw AgentBurnError.invalidOutput }
        return try Data(contentsOf: output)
    }
}
