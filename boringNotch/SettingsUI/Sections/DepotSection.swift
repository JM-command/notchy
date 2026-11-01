//
//  DepotSection.swift
//  Notchy
//
//  Page de Réglages du module Dépôt : conservation, espace utilisé, dossier.
//

import Defaults
import DepotCore
import SwiftUI

struct DepotPage: View {
    @ObservedObject private var controller = DepotController.shared
    @Default(.depotRetentionDays) private var retentionDays
    @State private var confirmClear = false

    var body: some View {
        Form {
            PageHeader(tab: .depot)
            Section {
                ModuleToggleRow(symbol: SettingsTab.depot.symbol, tint: SettingsTab.depot.tint,
                                title: "Activer le dépôt", detail: "Onglet Dépôt dans la notch ouverte.",
                                key: .moduleDepot)
            }
            Section("Conservation") {
                Picker("Supprimer les éléments après", selection: $retentionDays) {
                    ForEach(DepotRetention.allCases) { Text($0.title).tag($0.rawValue) }
                }
                HelpText("La purge a lieu au lancement, puis une fois par jour. Un original supprimé ailleurs reste disponible ici jusqu'à la purge.")
            }
            Section("Stockage") {
                LabeledContent("Éléments", value: "\(controller.items.count)")
                LabeledContent("Espace utilisé", value: DepotView.sizeText(controller.totalSize))
                if controller.isOverLimit {
                    Text("Le dépôt dépasse 2 Go. Retire des éléments ou réduis la durée de conservation.")
                        .font(.caption).foregroundStyle(.orange)
                }
                HStack {
                    Button("Ouvrir le dossier") { controller.openFolder() }
                    Button("Tout vider", role: .destructive) { confirmClear = true }
                        .disabled(controller.items.isEmpty)
                }
                HelpText("Les copies vivent dans ~/Library/Application Support/Notchy/Depot. Rien n'est envoyé sur le réseau.")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Vider tout le dépôt ?", isPresented: $confirmClear) {
            Button("Tout vider", role: .destructive) { controller.clearAll() }
        } message: {
            Text("Les copies gardées par Notchy seront supprimées. Tes fichiers d'origine ne sont pas touchés.")
        }
    }
}
