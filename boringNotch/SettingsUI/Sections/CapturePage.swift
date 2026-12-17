//
//  CapturePage.swift
//  Notchy
//
//  Page de Réglages du module Capture : raccourcis, format, dossier de sortie.
//

import AppKit
import CaptureCore
import Defaults
import KeyboardShortcuts
import SwiftUI

struct CapturePage: View {
    @ObservedObject private var module = CaptureModule.shared

    var body: some View {
        Form {
            PageHeader(tab: .capture)
            Section {
                ModuleToggleRow(symbol: SettingsTab.capture.symbol, tint: SettingsTab.capture.tint,
                                title: "Activer la capture", detail: "Onglet Capture dans la notch ouverte.",
                                key: .moduleCapture)
            }
            Section("Raccourcis") {
                KeyboardShortcuts.Recorder("Capturer une zone", name: .captureArea)
                KeyboardShortcuts.Recorder("Capturer l'écran entier", name: .captureFullscreen)
                KeyboardShortcuts.Recorder("Capturer et lire le texte", name: .captureText)
                KeyboardShortcuts.Recorder("Capture défilante", name: .captureScroll)
                HelpText("La capture de zone copie l'image. La lecture du texte (OCR) copie le texte reconnu. Échap annule la sélection. Capture défilante : choisis la zone, fais défiler, Entrée termine, Échap annule.")
            }
            Section("Enregistrement") {
                Picker("Format", selection: $module.settings.format) {
                    ForEach(CaptureFormat.allCases) { Text($0.title).tag($0) }
                }
                if module.settings.format == .jpeg {
                    LabeledContent("Qualité JPEG") {
                        Slider(value: $module.settings.jpegQuality, in: 0.5...1, step: 0.05).frame(width: 160)
                    }
                }
                LabeledContent("Dossier") {
                    Text(module.settings.outputFolder().path).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Choisir...") { chooseFolder() }
                    Button("Par défaut") { module.settings.customFolderPath = nil }
                        .disabled(module.settings.customFolderPath == nil)
                    Button("Ouvrir") { module.openOutputFolder() }
                }
                HelpText("Par défaut ~/Pictures/Notchy. Rien n'est enregistré tant que tu ne cliques pas sur Enregistrer. Aucun envoi sur le réseau.")
            }
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choisir"
        if panel.runModal() == .OK, let url = panel.url { module.settings.customFolderPath = url.path }
    }
}
