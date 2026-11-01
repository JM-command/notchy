import XCTest
@testable import NotchyShared

final class CodecTests: XCTestCase {
    func testEnvelopeRoundTripAndLineFraming() throws {
        let payload: JSONValue = .object(["session_id": .string("s1"), "hook_event_name": .string("PreToolUse"),
                                          "tool_input": .object(["timeout": .int(120000), "bg": .bool(false)])])
        let env = Envelope(expectsResponse: false, hookParentPid: 42, payload: payload)
        let line = try NotchyCodec.encodeLine(env)
        XCTAssertEqual(line.last, 0x0A)
        XCTAssertEqual(line.filter { $0 == 0x0A }.count, 1)
        let back = try NotchyCodec.decode(Envelope.self, from: line)
        XCTAssertEqual(back, env)
        XCTAssertEqual(back.hook.sessionId, "s1")
        XCTAssertEqual(back.hook.event, .preToolUse)
        XCTAssertEqual(back.hook.toolInput?["timeout"], .int(120000))
    }

    func testPayloadWithNewlinesInStringsStaysOneLine() throws {
        let env = Envelope(expectsResponse: false, payload: .object(["prompt": .string("a\nb")]))
        let line = try NotchyCodec.encodeLine(env)
        XCTAssertEqual(line.filter { $0 == 0x0A }.count, 1)
        XCTAssertEqual(try NotchyCodec.decode(Envelope.self, from: line).hook.prompt, "a\nb")
    }

    func testMissingFieldsAreTolerated() {
        let p = HookPayload(json: .object([:]))
        XCTAssertEqual(p.sessionId, "unknown")
        XCTAssertNil(p.event)
        XCTAssertNil(HookPayload(json: .object(["hook_event_name": .string("FutureEvent")])).event)
    }

    func testPermissionOutputAllow() throws {
        let data = try XCTUnwrap(HookOutput.permissionOutput(for: Response(decision: .allow)))
        XCTAssertEqual(String(decoding: data, as: UTF8.self),
                       #"{"hookSpecificOutput":{"decision":{"behavior":"allow"},"hookEventName":"PermissionRequest"}}"#)
    }

    func testPermissionOutputDenyWithMessageAndInterrupt() throws {
        let data = try XCTUnwrap(HookOutput.permissionOutput(for: Response(decision: .deny("Non", interrupt: true))))
        let json = try JSONDecoder().decode(JSONValue.self, from: data)
        let d = try XCTUnwrap(json["hookSpecificOutput"]?["decision"])
        XCTAssertEqual(d["behavior"], .string("deny"))
        XCTAssertEqual(d["message"], .string("Non"))
        XCTAssertEqual(d["interrupt"], .bool(true))
    }

    func testNoDecisionMeansNoOutput() {
        XCTAssertNil(HookOutput.permissionOutput(for: Response(decision: nil)))
    }

    func testBridgeIgnoresGarbageAndEmptyInput() {
        let o = BridgeClient.Options(socketPath: "/nonexistent/notchy.sock")
        XCTAssertNil(BridgeClient.run(stdin: Data(), options: o))
        XCTAssertNil(BridgeClient.run(stdin: Data("pas du json".utf8), options: o))
        XCTAssertNil(BridgeClient.run(stdin: Data("[1,2]".utf8), options: o))
    }

    func testBridgeIsNeutralAndFastWhenNotchyIsClosed() {
        let o = BridgeClient.Options(socketPath: "/nonexistent/notchy.sock")
        let start = Date()
        let out = BridgeClient.run(stdin: Data(#"{"hook_event_name":"PermissionRequest","session_id":"s"}"#.utf8), options: o)
        XCTAssertNil(out)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
    }
}
