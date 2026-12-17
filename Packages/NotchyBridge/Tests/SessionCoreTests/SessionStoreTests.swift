import XCTest
@testable import SessionCore
import NotchyShared

final class SessionStoreTests: XCTestCase {
    private func hook(_ event: String, session: String = "s1", _ extra: [String: JSONValue] = [:]) -> HookPayload {
        var o: [String: JSONValue] = ["hook_event_name": .string(event), "session_id": .string(session), "cwd": .string("/Users/x/proj")]
        extra.forEach { o[$0.key] = $0.value }
        return HookPayload(json: .object(o))
    }

    func testLifecycleStates() {
        let store = SessionStore()
        store.apply(hook("SessionStart"))
        XCTAssertEqual(store.session(id: "s1")?.state, .idle)
        XCTAssertEqual(store.session(id: "s1")?.projectName, "proj")

        store.apply(hook("UserPromptSubmit", ["prompt": .string("fais X")]))
        XCTAssertEqual(store.session(id: "s1")?.state, .working)
        XCTAssertEqual(store.session(id: "s1")?.lastUserPrompt, "fais X")

        store.apply(hook("PreToolUse", ["tool_name": .string("Bash")]))
        XCTAssertEqual(store.session(id: "s1")?.currentTool, "Bash")

        store.apply(hook("Stop", ["last_assistant_message": .string("Fini")]))
        let s = store.session(id: "s1")
        XCTAssertEqual(s?.state, .idle)
        XCTAssertEqual(s?.lastMessage, "Fini")
        XCTAssertNil(s?.currentTool)

        store.apply(hook("SessionEnd"))
        XCTAssertNil(store.session(id: "s1"))
    }

    func testSessionCreatedLazilyAndSortedByActivity() {
        nonisolated(unsafe) var t = Date(timeIntervalSince1970: 1000)
        let store = SessionStore(now: { t })
        store.apply(hook("PreToolUse", session: "a"))
        t += 10
        store.apply(hook("PreToolUse", session: "b"))
        XCTAssertEqual(store.sessions().map(\.id), ["b", "a"])
    }

    func testStopEmitsFinishedEvent() {
        let store = SessionStore()
        let box = EventBox()
        store.setEventHandler { box.add($0) }
        store.apply(hook("Stop"))
        XCTAssertTrue(box.events.contains { if case .sessionFinished = $0 { return true } else { return false } })
    }

    func testIdlePromptNotificationMeansWaitingInput() {
        let store = SessionStore()
        store.apply(hook("Notification", ["message": .string("Claude attend"), "notification_type": .string("idle_prompt")]))
        XCTAssertEqual(store.session(id: "s1")?.state, .waitingInput)
        XCTAssertEqual(store.session(id: "s1")?.lastMessage, "Claude attend")
    }

    func testPermissionAllowResolvesTicketAndRestoresState() {
        let store = SessionStore()
        let ticket = store.beginPermission(hook("PermissionRequest", ["tool_name": .string("Bash"),
                                                                       "tool_input": .object(["command": .string("ls")])]))
        XCTAssertEqual(store.session(id: "s1")?.state, .waitingPermission)
        let pending = store.pendingPermissions()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[0].toolName, "Bash")
        XCTAssertEqual(pending[0].toolInput?["command"], .string("ls"))

        XCTAssertTrue(store.resolve(requestId: ticket.id, decision: .allow))
        XCTAssertEqual(ticket.wait(timeout: 1), .decided(.allow))
        XCTAssertTrue(store.pendingPermissions().isEmpty)
        XCTAssertEqual(store.session(id: "s1")?.state, .working)
        XCTAssertFalse(store.resolve(requestId: ticket.id, decision: .allow), "double résolution refusée")
    }

    func testPermissionDeny() {
        let store = SessionStore()
        let box = EventBox()
        store.setEventHandler { box.add($0) }
        let ticket = store.beginPermission(hook("PermissionRequest"))
        store.resolve(requestId: ticket.id, decision: .deny("Non"))
        XCTAssertEqual(ticket.wait(timeout: 1), .decided(.deny("Non")))
        XCTAssertTrue(box.events.contains(.permissionResolved(requestId: ticket.id, resolution: .denied)))
    }

    func testTicketTimesOutAsCancelled() {
        let ticket = SessionStore().beginPermission(hook("PermissionRequest"))
        XCTAssertEqual(ticket.wait(timeout: 0.1, pollInterval: 0.02), .cancelled)
    }

    func testStopCancelsPendingPermissionOfThatSession() {
        let store = SessionStore()
        let t1 = store.beginPermission(hook("PermissionRequest", session: "s1"))
        let t2 = store.beginPermission(hook("PermissionRequest", session: "s2"))
        store.apply(hook("Stop", session: "s1"))
        XCTAssertEqual(t1.wait(timeout: 1), .cancelled)
        XCTAssertEqual(store.pendingPermissions().map(\.id), [t2.id])
    }

    func testCancelAll() {
        let store = SessionStore()
        let t = store.beginPermission(hook("PermissionRequest"))
        store.cancelAll()
        XCTAssertEqual(t.wait(timeout: 1), .cancelled)
        XCTAssertTrue(store.pendingPermissions().isEmpty)
        XCTAssertNotEqual(store.session(id: "s1")?.state, .waitingPermission)
    }

    func testPostToolUseClearsPermissionAnsweredInTerminal() {
        let store = SessionStore()
        let bash = store.beginPermission(hook("PermissionRequest", ["tool_name": .string("Bash"), "tool_use_id": .string("t1")]))
        _ = store.beginPermission(hook("PermissionRequest", ["tool_name": .string("Bash"), "tool_use_id": .string("t2")]))
        store.apply(hook("PostToolUse", ["tool_name": .string("Bash"), "tool_use_id": .string("t1")]))
        XCTAssertEqual(bash.wait(timeout: 0.1), .cancelled)
        XCTAssertEqual(store.pendingPermissions().map(\.toolUseId), ["t2"])
    }

    func testPostToolUseClearsQuestionAnsweredInTerminal() {
        let store = SessionStore()
        let input: JSONValue = .object(["questions": .array([.object(["question": .string("Q ?"), "options": .array([.object(["label": .string("A")])])])])])
        XCTAssertNotNil(store.beginQuestion(hook("PreToolUse", ["tool_name": .string("AskUserQuestion"), "tool_input": input])))
        store.apply(hook("PostToolUse", ["tool_name": .string("AskUserQuestion")]))
        XCTAssertTrue(store.pendingQuestions().isEmpty)
        XCTAssertEqual(store.session(id: "s1")?.state, .working)
    }

    func testCmuxLocationKeptOnSession() {
        let store = SessionStore()
        store.apply(hook("UserPromptSubmit", ["prompt": .string("go"),
            HookPayload.cmuxKey: .object(["workspace": .string("W1"), "surface": .string("S1")])]))
        XCTAssertEqual(store.session(id: "s1")?.cmuxWorkspaceId, "W1")
        XCTAssertEqual(store.session(id: "s1")?.cmuxSurfaceId, "S1")
    }

    func testNotificationMessageClearedWhenClaudeResumes() {
        let store = SessionStore()
        store.apply(hook("Notification", ["message": .string("Claude needs your permission")]))
        XCTAssertEqual(store.session(id: "s1")?.lastMessageIsNotification, true)
        store.apply(hook("PreToolUse", ["tool_name": .string("Bash")]))
        XCTAssertNil(store.session(id: "s1")?.lastMessage)
        store.apply(hook("Stop", ["last_assistant_message": .string("Fini")]))
        store.apply(hook("UserPromptSubmit", ["prompt": .string("suite")]))
        XCTAssertNil(store.session(id: "s1")?.lastMessage)
    }

    func testAskUserQuestionPermissionRequestNeedsNoResponse() {
        let p = hook("PermissionRequest", ["tool_name": .string("AskUserQuestion")])
        XCTAssertFalse(Envelope.needsResponse(p, provider: .claude))
        XCTAssertTrue(Envelope.needsResponse(hook("PermissionRequest", ["tool_name": .string("Bash")]), provider: .claude))
    }
}

final class EventBox: @unchecked Sendable {
    private let l = NSLock()
    private var _events: [StoreEvent] = []
    func add(_ e: StoreEvent) { l.lock(); _events.append(e); l.unlock() }
    var events: [StoreEvent] { l.lock(); defer { l.unlock() }; return _events }
}
