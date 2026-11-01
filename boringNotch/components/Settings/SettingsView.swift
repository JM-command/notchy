//
//  SettingsView.swift
//  boringNotch
//
//  Réglages minimaux de Notchy.
//

import Defaults
import LaunchAtLogin
import NotchyHooks
import SwiftUI

struct SettingsView: View {
    @Default(.menubarIcon) var menubarIcon
    @Default(.openNotchOnHover) var openNotchOnHover
    @Default(.minimumHoverDuration) var minimumHoverDuration
    @Default(.enableHaptics) var enableHaptics
    @Default(.showOnAllDisplays) var showOnAllDisplays
    @Default(.enableShadow) var enableShadow
    @StateObject private var hooks = HooksInstallController()

    var body: some View {
        Form {
            Section("Général") {
                LaunchAtLogin.Toggle("Lancer Notchy à l'ouverture de session")
                Defaults.Toggle("Afficher l'icône dans la barre de menu", key: .menubarIcon)
                Defaults.Toggle("Afficher sur tous les écrans", key: .showOnAllDisplays)
            }
            Section("Comportement") {
                Defaults.Toggle("Ouvrir la notch au survol", key: .openNotchOnHover)
                if openNotchOnHover {
                    Slider(value: $minimumHoverDuration, in: 0...1, step: 0.1) {
                        Text("Délai de survol : \(minimumHoverDuration, specifier: "%.1f") s")
                    }
                }
                Defaults.Toggle("Retour haptique", key: .enableHaptics)
            }
            Section("Apparence") {
                Defaults.Toggle("Ombre", key: .enableShadow)
            }
            HooksSection(controller: hooks)
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 420)
    }
}

/// Hooks Claude Code : prévisualisation (dry-run) puis confirmation explicite avant toute écriture.
private struct HooksSection: View {
    @ObservedObject var controller: HooksInstallController

    var body: some View {
        Section("Hooks Claude Code") {
            Text("Fichier : \(controller.settingsPath)")
                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            if let preview = controller.preview {
                VStack(alignment: .leading, spacing: 4) {
                    Text(preview.action == .install ? "Aperçu de l'installation (rien n'est écrit)" : "Aperçu de la désinstallation (rien n'est écrit)")
                        .font(.subheadline.bold())
                    ForEach(preview.report.changes, id: \.event) { change in
                        Text("\(Self.label(change.kind)) · \(change.event)").font(.caption.monospaced())
                    }
                    if !preview.hasChanges { Text("Aucun changement nécessaire.").font(.caption) }
                    else { Text("Une sauvegarde du fichier est créée avant l'écriture.").font(.caption).foregroundStyle(.secondary) }
                }
                HStack {
                    Button("Annuler") { controller.cancel() }
                    Spacer()
                    Button(preview.action == .install ? "Confirmer l'installation" : "Confirmer la désinstallation") { controller.confirm() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!preview.hasChanges)
                }
            } else {
                HStack {
                    Button("Installer les hooks…") { controller.prepare(.install) }
                    Button("Désinstaller…") { controller.prepare(.uninstall) }
                }
            }
            if let result = controller.lastResult { Text(result).font(.caption).foregroundStyle(.green) }
            if let error = controller.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
        }
    }

    static func label(_ kind: HookChangeKind) -> String {
        switch kind {
        case .added: return "Ajout"
        case .updated: return "Mise à jour"
        case .unchanged: return "Inchangé"
        case .removed: return "Retrait"
        }
    }
}
