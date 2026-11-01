import XCTest
@testable import NotchyHooks

final class HookSettingsTests: XCTestCase {
    let ping = "/Users/x/.ping-island/bin/ping-island-bridge --source claude"
    let bridge = "/opt/notchy/notchy-bridge"
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("nh-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.trashItem(at: dir, resultingItemURL: nil)
    }

    private func existingSettings() -> [String: Any] {
        [
            "model": "opus",
            "statusLine": ["type": "command", "command": "bash sl.sh"],
            "hooks": [
                "Stop": [["hooks": [["type": "command", "command": ping]]]],
                "PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "bun validator.ts"]]]],
                "PreCompact": [["matcher": "auto", "hooks": [["type": "command", "command": ping]]]],
            ] as [String: Any],
        ]
    }

    private func commands(_ root: [String: Any], _ event: String) -> [String] {
        let groups = (root["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
        return groups.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
    }

    func testInstallKeepsExistingHooksAndOtherKeys() throws {
        var root = existingSettings()
        let cmd = HookSettingsEditor.command(forBridge: bridge)
        let changes = try HookSettingsEditor.install(into: &root, command: cmd)
        XCTAssertEqual(changes.count, HookSettingsEditor.events.count)
        XCTAssertEqual(commands(root, "Stop"), [ping, cmd])
        XCTAssertEqual(commands(root, "PreToolUse"), ["bun validator.ts", cmd])
        XCTAssertEqual(commands(root, "PreCompact"), [ping, cmd])
        XCTAssertEqual(commands(root, "PermissionRequest"), [cmd])
        XCTAssertEqual(root["model"] as? String, "opus")
        XCTAssertNotNil(root["statusLine"])
    }

    func testInstallIsIdempotent() throws {
        var root = existingSettings()
        let cmd = HookSettingsEditor.command(forBridge: bridge)
        try HookSettingsEditor.install(into: &root, command: cmd)
        let once = root
        let changes = try HookSettingsEditor.install(into: &root, command: cmd)
        XCTAssertTrue(changes.allSatisfy { $0.kind == .unchanged })
        XCTAssertTrue((root as NSDictionary).isEqual(once as NSDictionary))
    }

    func testInstallUpdatesMovedBridgePathWithoutDuplicating() throws {
        var root = existingSettings()
        try HookSettingsEditor.install(into: &root, command: HookSettingsEditor.command(forBridge: bridge))
        let newCmd = HookSettingsEditor.command(forBridge: "/Applications/Notchy.app/Contents/Resources/notchy-bridge")
        let changes = try HookSettingsEditor.install(into: &root, command: newCmd)
        XCTAssertTrue(changes.allSatisfy { $0.kind == .updated })
        XCTAssertEqual(commands(root, "Stop"), [ping, newCmd])
    }

    func testUninstallRestoresOriginal() throws {
        let original = existingSettings()
        var root = original
        try HookSettingsEditor.install(into: &root, command: HookSettingsEditor.command(forBridge: bridge))
        let changes = try HookSettingsEditor.uninstall(from: &root)
        XCTAssertEqual(changes.count, HookSettingsEditor.events.count)
        XCTAssertTrue((root as NSDictionary).isEqual(original as NSDictionary))
    }

    func testUninstallOnSettingsWithoutOurHooksChangesNothing() throws {
        let original = existingSettings()
        var root = original
        XCTAssertTrue(try HookSettingsEditor.uninstall(from: &root).isEmpty)
        XCTAssertTrue((root as NSDictionary).isEqual(original as NSDictionary))
    }

    func testIsNotchyCommand() {
        XCTAssertTrue(HookSettingsEditor.isNotchyCommand("/a/notchy-bridge --source claude"))
        XCTAssertTrue(HookSettingsEditor.isNotchyCommand("'/a b/notchy-bridge' --source claude"))
        XCTAssertFalse(HookSettingsEditor.isNotchyCommand(ping))
        XCTAssertFalse(HookSettingsEditor.isNotchyCommand("echo notchy-bridge"))
    }

    func testCommandQuotesPathsWithSpaces() {
        let c = HookSettingsEditor.command(forBridge: "/Users/x/Library/Application Support/Notchy/notchy-bridge")
        XCTAssertEqual(c, "'/Users/x/Library/Application Support/Notchy/notchy-bridge' --source claude")
        XCTAssertTrue(HookSettingsEditor.isNotchyCommand(c))
    }

    func testMalformedHooksStructureThrows() {
        var root: [String: Any] = ["hooks": ["Stop": "oups"]]
        XCTAssertThrowsError(try HookSettingsEditor.install(into: &root, command: "x/notchy-bridge"))
        var root2: [String: Any] = ["hooks": []]
        XCTAssertThrowsError(try HookSettingsEditor.install(into: &root2, command: "x/notchy-bridge"))
    }

    // MARK: Fichier (toujours temporaire)

    private func writeSettings(_ obj: [String: Any]) throws -> String {
        let p = dir.appendingPathComponent("settings.json").path
        try JSONSerialization.data(withJSONObject: obj).write(to: URL(fileURLWithPath: p))
        return p
    }

    func testDryRunWritesNothing() throws {
        let p = try writeSettings(existingSettings())
        let before = try Data(contentsOf: URL(fileURLWithPath: p))
        let r = try HookInstaller(settingsPath: p).install(bridgePath: bridge, dryRun: true)
        XCTAssertFalse(r.wrote)
        XCTAssertNil(r.backupPath)
        XCTAssertTrue(r.resultingJSON.contains("notchy-bridge"))
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: p)), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["settings.json"])
    }

    func testInstallWritesBackupThenUninstallRestoresContent() throws {
        let original = existingSettings()
        let p = try writeSettings(original)
        let inst = HookInstaller(settingsPath: p)
        let r = try inst.install(bridgePath: bridge, dryRun: false)
        XCTAssertTrue(r.wrote)
        let backup = try XCTUnwrap(r.backupPath)
        XCTAssertTrue(backup.contains(".notchy-backup-"))
        let backedUp = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: backup))) as! NSDictionary
        XCTAssertTrue(backedUp.isEqual(original as NSDictionary))

        let second = try inst.install(bridgePath: bridge, dryRun: false)
        XCTAssertFalse(second.wrote, "deuxième install : rien à changer, pas de nouvelle sauvegarde")

        let u = try inst.uninstall(dryRun: false)
        XCTAssertTrue(u.wrote)
        let after = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: p))) as! NSDictionary
        XCTAssertTrue(after.isEqual(original as NSDictionary))
    }

    func testInvalidJSONIsNeverOverwritten() throws {
        let p = dir.appendingPathComponent("settings.json").path
        try Data("{ pas du json".utf8).write(to: URL(fileURLWithPath: p))
        XCTAssertThrowsError(try HookInstaller(settingsPath: p).install(bridgePath: bridge, dryRun: false))
        XCTAssertEqual(try String(contentsOfFile: p), "{ pas du json")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["settings.json"])
    }

    func testMissingFileIsCreated() throws {
        let p = dir.appendingPathComponent("sub/settings.json").path
        let r = try HookInstaller(settingsPath: p).install(bridgePath: bridge, dryRun: false)
        XCTAssertTrue(r.wrote)
        XCTAssertNil(r.backupPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: p))
    }

    func testPermissionsAndSymlinkArePreserved() throws {
        let real = dir.appendingPathComponent("real.json")
        try JSONSerialization.data(withJSONObject: existingSettings()).write(to: real)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: real.path)
        let link = dir.appendingPathComponent("settings.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        _ = try HookInstaller(settingsPath: link.path).install(bridgePath: bridge, dryRun: false)
        let attrs = try FileManager.default.attributesOfItem(atPath: real.path)
        XCTAssertEqual(attrs[.posixPermissions] as? Int, 0o600)
        XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: link.path))
        XCTAssertTrue(try String(contentsOf: real).contains("notchy-bridge"))
    }
}
