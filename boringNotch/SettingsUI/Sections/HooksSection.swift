//
//  HooksSection.swift
//  boringNotch
//
//  Section de Réglages isolée (Notchy).
//

import NotchyHooks
import SwiftUI

/// Hooks Claude Code et Codex : prévisualisation (dry-run) puis confirmation explicite avant toute écriture.
struct HooksSection: View {
    @ObservedObject var controller: HooksInstallController
    @StateObject private var codex = HooksInstallController(target: .codex)

    var body: some View {
        HooksTargetSection(controller: controller)
        HooksTargetSection(controller: codex)
    }
}

private struct HooksTargetSection: View {
    @ObservedObject var controller: HooksInstallController

    private var note: String {
        switch controller.target {
        case .claude:
            return "Permissions et questions (AskUserQuestion) apparaissent dans la notch avec des boutons de réponse."
        case .codex:
            return "Permissions oui/non avec boutons. Codex n'expose aucun moyen de répondre à une question depuis un hook : la notch s'ouvre, la réponse se donne dans le terminal."
        }
    }

    var body: some View {
        Section("Hooks \(controller.target.displayName)") {
            Text(note).font(.caption).foregroundStyle(.secondary)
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
                    Button("Installer les hooks \(controller.target.displayName)…") { controller.prepare(.install) }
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
