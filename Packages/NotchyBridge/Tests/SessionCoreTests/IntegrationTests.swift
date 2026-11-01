import XCTest
@testable import SessionCore
import NotchyShared

final class IntegrationTests: XCTestCase {
    var dir: URL!
    var sock: String { dir.appendingPathComponent("n.sock").path }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ni-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    override func tearDownWithError() throws {
        try FileManager.default.trashItem(at: dir, resultingItemURL: nil)
    }

    private func json(_ event: String, session: String = "s1", extra: String = "") -> Data {
        Data(#"{"session_id":"\#(session)","cwd":"/Users/x/proj","hook_event_name":"\#(event)"\#(extra)}"#.utf8)
    }

    private func options(decisionTimeout: TimeInterval = 5) -> BridgeClient.Options {
        BridgeClient.Options(socketPath: sock, connectTimeout: 0.5, decisionTimeout: decisionTimeout, parentPid: 1)
    }

    private func waitUntil(_ timeout: TimeInterval = 3, _ cond: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if cond() { return true }; Thread.sleep(forTimeInterval: 0.02) }
        return cond()
    }

    func testSocketIsPrivate() throws {
        let server = HookSocketServer(socketPath: sock, store: SessionStore())
        try server.start()
        defer { server.stop() }
        let attrs = try FileManager.default.attributesOfItem(atPath: sock)
        XCTAssertEqual((attrs[.posixPermissions] as? Int ?? 0) & 0o077, 0)
    }

    func testPlainEventReachesStoreAndBridgeReturnsNothing() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }

        let out = BridgeClient.run(stdin: json("UserPromptSubmit", extra: #","prompt":"salut""#), options: options())
        XCTAssertNil(out)
        XCTAssertTrue(waitUntil { store.session(id: "s1")?.lastUserPrompt == "salut" })
        XCTAssertEqual(store.session(id: "s1")?.hookParentPid, 1)
    }

    func testPermissionApprovedFromStore() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }

        let result = ResultBox()
        let t = Thread { result.set(BridgeClient.run(stdin: self.json("PermissionRequest", extra: #","tool_name":"Bash","tool_input":{"command":"ls"}"#), options: self.options())) }
        t.start()
        XCTAssertTrue(waitUntil { !store.pendingPermissions().isEmpty })
        let req = store.pendingPermissions()[0]
        XCTAssertEqual(req.toolName, "Bash")
        store.resolve(requestId: req.id, decision: .allow)
        XCTAssertTrue(waitUntil { result.done })
        let out = try XCTUnwrap(result.value)
        let j = try JSONDecoder().decode(JSONValue.self, from: out)
        XCTAssertEqual(j["hookSpecificOutput"]?["decision"]?["behavior"], .string("allow"))
    }

    func testPermissionDeniedWithMessage() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        let result = ResultBox()
        Thread { result.set(BridgeClient.run(stdin: self.json("PermissionRequest"), options: self.options())) }.start()
        XCTAssertTrue(waitUntil { !store.pendingPermissions().isEmpty })
        store.resolve(requestId: store.pendingPermissions()[0].id, decision: .deny("Refusé depuis Notchy"))
        XCTAssertTrue(waitUntil { result.done })
        let j = try JSONDecoder().decode(JSONValue.self, from: try XCTUnwrap(result.value))
        XCTAssertEqual(j["hookSpecificOutput"]?["decision"]?["message"], .string("Refusé depuis Notchy"))
    }

    func testServerStopMidPermissionYieldsNeutralBridge() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        let result = ResultBox()
        Thread { result.set(BridgeClient.run(stdin: self.json("PermissionRequest"), options: self.options(decisionTimeout: 10))) }.start()
        XCTAssertTrue(waitUntil { !store.pendingPermissions().isEmpty })
        server.stop()  // équivalent d'un arrêt de Notchy
        XCTAssertTrue(waitUntil { result.done })
        XCTAssertNil(result.value)
        XCTAssertTrue(store.pendingPermissions().isEmpty)
    }

    func testBridgeTimeoutIsNeutralAndServerCancels() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        let out = BridgeClient.run(stdin: json("PermissionRequest"), options: options(decisionTimeout: 0.3))
        XCTAssertNil(out)
        XCTAssertTrue(waitUntil { store.pendingPermissions().isEmpty }, "bridge parti : demande annulée côté app")
    }

    func testServerPermissionTimeoutClosesConnection() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store, permissionTimeout: 0.3)
        try server.start()
        defer { server.stop() }
        let start = Date()
        let out = BridgeClient.run(stdin: json("PermissionRequest"), options: options(decisionTimeout: 5))
        XCTAssertNil(out)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
        XCTAssertTrue(store.pendingPermissions().isEmpty)
    }

    func testStaleSocketFileIsReplacedAndLiveOneIsRefused() throws {
        FileManager.default.createFile(atPath: sock, contents: Data())  // reste d'un crash
        let s1 = HookSocketServer(socketPath: sock, store: SessionStore())
        try s1.start()
        defer { s1.stop() }
        let s2 = HookSocketServer(socketPath: sock, store: SessionStore())
        XCTAssertThrowsError(try s2.start()) { XCTAssertEqual($0 as? SocketError, .alreadyRunning) }
    }

    func testInsecureSocketDirectoryIsRejected() throws {
        let open = dir.appendingPathComponent("open")
        try FileManager.default.createDirectory(at: open, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o777])
        chmod(open.path, 0o777)
        let server = HookSocketServer(socketPath: open.appendingPathComponent("n.sock").path, store: SessionStore())
        XCTAssertThrowsError(try server.start())
    }

    private let askInput = #","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Quel framework ?","header":"Framework","options":[{"label":"React","description":"UI"},{"label":"Vue"}],"multiSelect":false}]}"#

    func testAskUserQuestionRoundTrip() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        let result = ResultBox()
        Thread { result.set(BridgeClient.run(stdin: self.json("PreToolUse", extra: self.askInput), options: self.options())) }.start()
        XCTAssertTrue(waitUntil { !store.pendingQuestions().isEmpty })
        let q = store.pendingQuestions()[0]
        XCTAssertEqual(q.questions[0].options.map(\.label), ["React", "Vue"])
        XCTAssertEqual(store.session(id: "s1")?.state, .waitingInput)
        store.answer(questionId: q.id, answers: ["Quel framework ?": "React"])
        XCTAssertTrue(waitUntil { result.done })
        let j = try JSONDecoder().decode(JSONValue.self, from: try XCTUnwrap(result.value))
        let hso = try XCTUnwrap(j["hookSpecificOutput"])
        XCTAssertEqual(hso["hookEventName"], .string("PreToolUse"))
        XCTAssertEqual(hso["permissionDecision"], .string("allow"))
        XCTAssertEqual(hso["updatedInput"]?["answers"]?["Quel framework ?"], .string("React"))
        XCTAssertNotNil(hso["updatedInput"]?["questions"], "questions renvoyées intactes")
        XCTAssertTrue(waitUntil { store.session(id: "s1")?.state == .working })
    }

    func testQuestionDismissedYieldsNeutralBridge() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        let result = ResultBox()
        Thread { result.set(BridgeClient.run(stdin: self.json("PreToolUse", extra: self.askInput), options: self.options())) }.start()
        XCTAssertTrue(waitUntil { !store.pendingQuestions().isEmpty })
        store.cancelQuestion(questionId: store.pendingQuestions()[0].id)
        XCTAssertTrue(waitUntil { result.done })
        XCTAssertNil(result.value)
    }

    func testOrdinaryPreToolUseDoesNotBlock() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        let out = BridgeClient.run(stdin: json("PreToolUse", extra: #","tool_name":"Bash","tool_input":{"command":"ls"}"#), options: options())
        XCTAssertNil(out)
        XCTAssertTrue(waitUntil { store.session(id: "s1")?.currentTool == "Bash" })
        XCTAssertTrue(store.pendingQuestions().isEmpty)
    }

    func testCodexPermissionHasProviderAndNoInterrupt() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        var opts = options(); opts.source = "codex"
        let result = ResultBox()
        Thread { result.set(BridgeClient.run(stdin: self.json("PermissionRequest", session: "cx", extra: #","tool_name":"Bash","tool_input":{"command":"ls"}"#), options: opts)) }.start()
        XCTAssertTrue(waitUntil { !store.pendingPermissions().isEmpty })
        let req = store.pendingPermissions()[0]
        XCTAssertEqual(req.provider, .codex)
        XCTAssertEqual(store.session(id: "cx")?.provider, .codex)
        store.resolve(requestId: req.id, decision: .deny("non", interrupt: true))
        XCTAssertTrue(waitUntil { result.done })
        let d = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: try XCTUnwrap(result.value))["hookSpecificOutput"]?["decision"])
        XCTAssertEqual(d["behavior"], .string("deny"))
        XCTAssertNil(d["interrupt"], "interrupt fait échouer la décision côté Codex")
    }

    func testCodexAskUserQuestionNeverBlocks() throws {
        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }
        var opts = options(); opts.source = "codex"
        XCTAssertNil(BridgeClient.run(stdin: json("PreToolUse", session: "cx", extra: askInput), options: opts))
        XCTAssertTrue(store.pendingQuestions().isEmpty)
    }

    func testCodexUserInputToolRaisesInputNeededWithoutBlocking() throws {
        let store = SessionStore()
        let events = EventLog()
        store.setEventHandler { events.add($0) }
        store.apply(HookPayload(json: try JSONDecoder().decode(JSONValue.self, from: json("PreToolUse", session: "cx", extra: #","tool_name":"request_user_input""#))), provider: .codex)
        XCTAssertEqual(store.session(id: "cx")?.state, .waitingInput)
        XCTAssertTrue(events.all.contains { if case .inputNeeded = $0 { return true } else { return false } })
    }

    /// Test de bout en bout avec le vrai binaire, s'il a été compilé (`swift build`).
    func testRealBridgeBinary() throws {
        let products = Bundle(for: IntegrationTests.self).bundleURL.deletingLastPathComponent()
        let bin = products.appendingPathComponent("notchy-bridge")
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: bin.path), "binaire absent")

        let store = SessionStore()
        let server = HookSocketServer(socketPath: sock, store: store)
        try server.start()
        defer { server.stop() }

        func run(_ input: Data, socket: String) throws -> (Data, Int32) {
            let p = Process()
            p.executableURL = bin
            p.arguments = ["--source", "claude", "--socket", socket]
            let inPipe = Pipe(), outPipe = Pipe()
            p.standardInput = inPipe; p.standardOutput = outPipe
            try p.run()
            inPipe.fileHandleForWriting.write(input)
            try inPipe.fileHandleForWriting.close()
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (data, p.terminationStatus)
        }

        // Notchy fermé : sortie vide, exit 0, vite.
        let t0 = Date()
        let (closedOut, closedCode) = try run(json("PermissionRequest"), socket: dir.appendingPathComponent("absent.sock").path)
        XCTAssertEqual(closedCode, 0)
        XCTAssertTrue(closedOut.isEmpty)
        XCTAssertLessThan(Date().timeIntervalSince(t0), 2)

        // Avec Notchy : approbation.
        let approver = Thread {
            while store.pendingPermissions().isEmpty { Thread.sleep(forTimeInterval: 0.02) }
            store.resolve(requestId: store.pendingPermissions()[0].id, decision: .allow)
        }
        approver.start()
        let (out, code) = try run(json("PermissionRequest"), socket: sock)
        XCTAssertEqual(code, 0)
        XCTAssertTrue(String(decoding: out, as: UTF8.self).contains(#""behavior":"allow""#))
    }
}

final class ResultBox: @unchecked Sendable {
    private let l = NSLock()
    private var v: Data?
    private var d = false
    func set(_ x: Data?) { l.lock(); v = x; d = true; l.unlock() }
    var done: Bool { l.lock(); defer { l.unlock() }; return d }
    var value: Data? { l.lock(); defer { l.unlock() }; return v }
}

final class EventLog: @unchecked Sendable {
    private let l = NSLock()
    private var v: [StoreEvent] = []
    func add(_ e: StoreEvent) { l.lock(); v.append(e); l.unlock() }
    var all: [StoreEvent] { l.lock(); defer { l.unlock() }; return v }
}
