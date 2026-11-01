import Foundation

public struct InstallReport: Equatable, Sendable {
    public var settingsPath: String
    public var changes: [HookChange]
    public var backupPath: String?
    public var wrote: Bool
    /// JSON qui serait (ou a été) écrit.
    public var resultingJSON: String
}

/// Agent dont on configure les hooks.
public enum HookTarget: String, CaseIterable, Sendable {
    case claude, codex

    public var displayName: String { self == .claude ? "Claude Code" : "Codex" }
    public var source: String { rawValue }
    public var specs: [HookSettingsEditor.EventSpec] { self == .claude ? HookSettingsEditor.events : HookSettingsEditor.codexEvents }

    /// ~/.claude/settings.json ou ~/.codex/hooks.json (jamais auth.json ni config.toml).
    public var defaultPath: String {
        NSString(string: self == .claude ? "~/.claude/settings.json" : "~/.codex/hooks.json").expandingTildeInPath
    }
}

/// Lecture / sauvegarde / écriture atomique de settings.json autour de `HookSettingsEditor`.
public struct HookInstaller {
    public static var defaultSettingsPath: String {
        NSString(string: "~/.claude/settings.json").expandingTildeInPath
    }

    public var settingsPath: String
    public var target: HookTarget
    public var now: () -> Date

    public init(settingsPath: String? = nil, target: HookTarget = .claude, now: @escaping () -> Date = { Date() }) {
        self.settingsPath = settingsPath ?? target.defaultPath
        self.target = target
        self.now = now
    }

    public func install(bridgePath: String, dryRun: Bool) throws -> InstallReport {
        try run(dryRun: dryRun) { try HookSettingsEditor.install(into: &$0, command: HookSettingsEditor.command(forBridge: bridgePath, source: target.source), specs: target.specs) }
    }

    public func uninstall(dryRun: Bool) throws -> InstallReport {
        try run(dryRun: dryRun) { try HookSettingsEditor.uninstall(from: &$0) }
    }

    private func run(dryRun: Bool, edit: (inout [String: Any]) throws -> [HookChange]) throws -> InstallReport {
        let url = URL(fileURLWithPath: settingsPath).resolvingSymlinksInPath()
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: url.path)

        var root: [String: Any] = [:]
        if exists {
            let data = try Data(contentsOf: url)
            if !data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) {
                guard let obj = try? JSONSerialization.jsonObject(with: data), let d = obj as? [String: Any] else {
                    throw HookInstallError.invalidSettings("le fichier n'est pas un objet JSON")
                }
                root = d
            }
        }
        let original = root
        let changes = try edit(&root)
        let changed = !(root as NSDictionary).isEqual(original as NSDictionary)

        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        let json = String(decoding: out, as: UTF8.self) + "\n"

        var report = InstallReport(settingsPath: url.path, changes: changes, backupPath: nil, wrote: false, resultingJSON: json)
        guard changed, !dryRun else { return report }

        let perms = (try? fm.attributesOfItem(atPath: url.path))?[.posixPermissions]
        if exists {
            let backup = uniqueBackupPath(for: url)
            try fm.copyItem(atPath: url.path, toPath: backup)
            report.backupPath = backup
        } else {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data(json.utf8).write(to: url, options: .atomic)
        if let perms { try? fm.setAttributes([.posixPermissions: perms], ofItemAtPath: url.path) }
        report.wrote = true
        return report
    }

    private func uniqueBackupPath(for url: URL) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        let base = url.path + ".notchy-backup-" + f.string(from: now())
        var candidate = base
        var n = 1
        while FileManager.default.fileExists(atPath: candidate) { n += 1; candidate = base + "-\(n)" }
        return candidate
    }
}
