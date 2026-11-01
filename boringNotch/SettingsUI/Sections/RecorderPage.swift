//
//  RecorderPage.swift
//  Notchy
//
//  Page de Réglages du module Enregistreur : raccourci, caméra, micro, dossier de sortie.
//

import AppKit
import KeyboardShortcuts
import RecorderCore
import RecorderKit
import SwiftUI

struct RecorderPage: View {
    @ObservedObject private var module = RecorderModule.shared
    @State private var permissions = Self.currentPermissions()

    var body: some View {
        Form {
            PageHeader(tab: .recorder)
            Section {
                ModuleToggleRow(symbol: SettingsTab.recorder.symbol, tint: SettingsTab.recorder.tint,
                                title: "Activer l'enregistreur", detail: "Onglet Enregistreur et minuteur dans la barre fermée.",
                                key: .moduleRecorder)
            }
            Section("Raccourci") {
                KeyboardShortcuts.Recorder("Démarrer / arrêter", name: .recorderToggle)
                KeyboardShortcuts.Recorder("Enregistrer en GIF", name: .recorderGifToggle)
                HelpText("Distinct du Mode enregistrement (Option+R) qui masque la notch. Le raccourci GIF enregistre, convertit, puis met le MP4 temporaire à la corbeille.")
            }
            Section("Bulle caméra") {
                Picker("Caméra", selection: Binding(get: { module.cameraTag }, set: { module.cameraTag = $0 })) {
                    Text("Aucune caméra").tag(DeviceSelection.noneTag)
                    Text("Caméra par défaut").tag(DeviceSelection.defaultTag)
                    ForEach(module.cameras) { Text($0.name).tag($0.id) }
                    if let id = module.settings.cameraID, !module.cameras.contains(where: { $0.id == id }) {
                        Text("Caméra introuvable").tag(id)
                    }
                }
                Picker("Taille", selection: $module.settings.bubbleSize) {
                    ForEach(BubbleSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Miroir", isOn: $module.settings.mirror)
                Toggle("Inclure la bulle dans la vidéo", isOn: $module.settings.bubbleInVideo)
                HelpText("La bulle est une fenêtre flottante que tu déplaces à la souris. Les autres fenêtres de Notchy ne sont jamais enregistrées.")
            }
            Section("Son") {
                Picker("Source", selection: $module.settings.audioMode) {
                    ForEach(AudioSourceMode.allCases) { Text($0.title).tag($0) }
                }
                if module.settings.audioMode.usesMicrophone {
                    Picker("Micro", selection: Binding(get: { module.microphoneTag }, set: { module.microphoneTag = $0 })) {
                        Text("Micro par défaut").tag(DeviceSelection.defaultTag)
                        ForEach(module.microphones) { Text($0.name).tag($0.id) }
                        if let id = module.settings.microphoneID, !module.microphones.contains(where: { $0.id == id }) {
                            Text("Micro introuvable").tag(id)
                        }
                    }
                }
                HelpText("Le son de l'ordinateur exclut celui de Notchy. Micro et ordinateur sont mixés dans une seule piste AAC stéréo. Si un périphérique choisi disparaît, le défaut du système est utilisé. Le GIF direct n'enregistre jamais de son.")
            }
            Section("GIF") {
                Picker("Images par seconde", selection: $module.settings.gifFPS) {
                    ForEach(GifFPS.allCases) { Text($0.title).tag($0) }
                }
                Picker("Largeur maximale", selection: $module.settings.gifWidth) {
                    ForEach(GifWidth.allCases) { Text($0.title).tag($0) }
                }
                HelpText("Boucle infinie, jamais agrandi, 256 couleurs. Baisser les images par seconde et la largeur réduit le poids. Au-delà de 900 images, la fréquence baisse d'elle-même.")
            }
            Section("Fichiers") {
                LabeledContent("Dossier") {
                    Text(module.settings.outputFolder().path).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Choisir...") { chooseFolder() }
                    Button("Par défaut") { module.settings.customFolderPath = nil }
                        .disabled(module.settings.customFolderPath == nil)
                    Button("Ouvrir") { module.openOutputFolder() }
                }
                HelpText("Par défaut ~/Movies/Notchy, en MP4 (H.264). Aucun envoi sur le réseau.")
            }
            Section("Permissions") {
                permissionRow("Enregistrement de l'écran", granted: permissions.screen,
                              pane: "Privacy_ScreenCapture")
                permissionRow("Caméra", granted: permissions.camera, pane: "Privacy_Camera")
                permissionRow("Micro", granted: permissions.microphone, pane: "Privacy_Microphone")
            }
        }
        .formStyle(.grouped)
        .onAppear { module.refreshDevices() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions = Self.currentPermissions()
        }
    }

    private static func currentPermissions() -> (screen: Bool, camera: Bool, microphone: Bool) {
        (RecorderPermissions.screenGranted, RecorderPermissions.cameraStatus == .authorized, RecorderPermissions.microphoneStatus == .authorized)
    }

    private func permissionRow(_ title: String, granted: Bool, pane: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(granted ? "Autorisé" : "À autoriser").foregroundStyle(granted ? .green : .secondary)
                Button("Ouvrir") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
                }
            }
        }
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
