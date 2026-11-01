//
//  HooksInstallController.swift
//  Notchy
//
//  Installation / désinstallation des hooks Claude Code. Toujours en deux temps : dry-run affiché,
//  puis confirmation explicite. Rien n'est écrit sans le second clic.
//  `NOTCHY_SETTINGS_PATH` redirige vers un autre fichier (tests).
//

import Foundation
import NotchyHooks

@MainActor
final class HooksInstallController: ObservableObject {
    enum Action: Equatable { case install, uninstall }

    struct Preview: Equatable {
        let action: Action
        let report: InstallReport

        var hasChanges: Bool { report.changes.contains { $0.kind != .unchanged } }
    }

    @Published private(set) var preview: Preview?
    @Published private(set) var lastResult: String?
    @Published private(set) var errorMessage: String?

    private var installer: HookInstaller {
        if let path = ProcessInfo.processInfo.environment["NOTCHY_SETTINGS_PATH"], !path.isEmpty {
            return HookInstaller(settingsPath: path)
        }
        return HookInstaller()
    }

    static var bridgePath: String {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/notchy-bridge").path
    }

    var settingsPath: String { installer.settingsPath }

    /// Étape 1 : dry-run, aucune écriture.
    func prepare(_ action: Action) {
        errorMessage = nil
        lastResult = nil
        do {
            let report: InstallReport
            switch action {
            case .install: report = try installer.install(bridgePath: Self.bridgePath, dryRun: true)
            case .uninstall: report = try installer.uninstall(dryRun: true)
            }
            preview = Preview(action: action, report: report)
        } catch {
            preview = nil
            errorMessage = "\(error)"
        }
    }

    /// Étape 2 : écriture, seulement depuis le bouton de confirmation.
    func confirm() {
        guard let preview else { return }
        do {
            let report: InstallReport
            switch preview.action {
            case .install: report = try installer.install(bridgePath: Self.bridgePath, dryRun: false)
            case .uninstall: report = try installer.uninstall(dryRun: false)
            }
            lastResult = report.wrote
                ? "Écrit dans \(report.settingsPath)" + (report.backupPath.map { ". Sauvegarde : \($0)" } ?? "")
                : "Rien à modifier."
            self.preview = nil
        } catch {
            errorMessage = "\(error)"
        }
    }

    func cancel() { preview = nil }
}
