import Foundation
import NotchyHooks

// notchy-install [--target claude|codex] [--settings <chemin>] [--bridge <chemin>] [--dry-run] [--uninstall]
// Sans --settings, vise ~/.claude/settings.json (ou ~/.codex/hooks.json avec --target codex) : à ne lancer qu'avec l'accord de l'utilisateur.

func fail(_ m: String) -> Never {
    FileHandle.standardError.write(Data((m + "\n").utf8))
    exit(1)
}

var settings: String?
var target = HookTarget.claude
var bridge: String?
var dryRun = false
var uninstall = false

var args = Array(CommandLine.arguments.dropFirst())
while let a = args.first {
    args.removeFirst()
    switch a {
    case "--settings": guard let v = args.first else { fail("--settings attend un chemin") }; settings = v; args.removeFirst()
    case "--bridge": guard let v = args.first else { fail("--bridge attend un chemin") }; bridge = v; args.removeFirst()
    case "--target":
        guard let v = args.first, let t = HookTarget(rawValue: v) else { fail("--target attend claude ou codex") }
        target = t; args.removeFirst()
    case "--dry-run": dryRun = true
    case "--uninstall": uninstall = true
    case "-h", "--help":
        print("Usage : notchy-install [--target claude|codex] [--settings <chemin>] [--bridge <chemin>] [--dry-run] [--uninstall]")
        exit(0)
    default: fail("Option inconnue : \(a)")
    }
}

do {
    let installer = HookInstaller(settingsPath: settings, target: target)
    let report: InstallReport
    if uninstall {
        report = try installer.uninstall(dryRun: dryRun)
    } else {
        let selfPath = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let path = bridge ?? selfPath.deletingLastPathComponent().appendingPathComponent("notchy-bridge").path
        let abs = URL(fileURLWithPath: path).standardizedFileURL.path
        guard FileManager.default.isExecutableFile(atPath: abs) else { fail("Bridge introuvable ou non exécutable : \(abs)") }
        report = try installer.install(bridgePath: abs, dryRun: dryRun)
    }
    print("Fichier : \(report.settingsPath)")
    for c in report.changes { print("  \(c.kind.rawValue)\t\(c.event)") }
    if dryRun {
        print("\n[dry-run] aucun fichier modifié. Résultat :\n\(report.resultingJSON)")
    } else if report.wrote {
        print("Écrit." + (report.backupPath.map { " Sauvegarde : \($0)" } ?? ""))
    } else {
        print("Rien à changer.")
    }
} catch {
    fail("\(error)")
}
