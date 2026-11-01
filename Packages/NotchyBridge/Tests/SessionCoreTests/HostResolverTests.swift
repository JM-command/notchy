import XCTest
@testable import SessionCore

private struct FakeTable: ProcessTable {
    var procs: [Int32: ProcessInfoLite]
    func info(pid: Int32) -> ProcessInfoLite? { procs[pid] }
}

final class HostResolverTests: XCTestCase {
    func testWalksUpToTerminalAndKeepsTty() {
        let table = FakeTable(procs: [
            500: .init(pid: 500, parentPid: 400, ttyPath: "/dev/ttys003"), // claude
            400: .init(pid: 400, parentPid: 300, ttyPath: "/dev/ttys003"), // zsh
            300: .init(pid: 300, parentPid: 1, ttyPath: nil),              // Terminal
        ])
        let host = HostResolver.resolve(pid: 500, table: table) { $0 == 300 ? .some("com.apple.Terminal") : .none }
        XCTAssertEqual(host, SessionHost(appPid: 300, bundleId: "com.apple.Terminal", ttyPath: "/dev/ttys003"))
    }

    func testElectronHelperIsSkippedUntilMainApp() {
        let table = FakeTable(procs: [
            50: .init(pid: 50, parentPid: 40, ttyPath: "/dev/ttys010"),
            40: .init(pid: 40, parentPid: 30, ttyPath: nil), // Code Helper (pas une app normale)
            30: .init(pid: 30, parentPid: 2, ttyPath: nil),  // Code
        ])
        let host = HostResolver.resolve(pid: 50, table: table) { $0 == 30 ? .some("com.microsoft.VSCode") : .none }
        XCTAssertEqual(host?.appPid, 30)
        XCTAssertEqual(host?.bundleId, "com.microsoft.VSCode")
    }

    func testNoGuiAppReturnsNil() {
        let table = FakeTable(procs: [
            9: .init(pid: 9, parentPid: 8, ttyPath: nil),
            8: .init(pid: 8, parentPid: 1, ttyPath: nil),
        ])
        XCTAssertNil(HostResolver.resolve(pid: 9, table: table) { _ in .none })
    }

    func testDeadProcessAndLoopsReturnNil() {
        XCTAssertNil(HostResolver.resolve(pid: 77, table: FakeTable(procs: [:])) { _ in .none })
        let loop = FakeTable(procs: [
            5: .init(pid: 5, parentPid: 6), 6: .init(pid: 6, parentPid: 5),
        ])
        XCTAssertNil(HostResolver.resolve(pid: 5, table: loop) { _ in .none })
    }

    func testSystemTableFindsCurrentProcess() {
        let me = getpid()
        let info = SystemProcessTable().info(pid: me)
        XCTAssertEqual(info?.pid, me)
        XCTAssertEqual(info?.parentPid, getppid())
    }
}
