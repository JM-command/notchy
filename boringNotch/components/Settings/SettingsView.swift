//
//  SettingsView.swift
//  boringNotch
//
//  Réglages minimaux de Notchy.
//

import Defaults
import KeyboardShortcuts
import ScreenToolsCore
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
    @StateObject private var screenTools = ScreenToolsModule.shared
    @ObservedObject private var recording = RecordingMode.shared

    var body: some View {
        Form {
            Section("Général") {
                LaunchAtLogin.Toggle("Lancer Notchy à l'ouverture de session")
                Defaults.Toggle("Afficher l'icône dans la barre de menu", key: .menubarIcon)
                Defaults.Toggle("Afficher sur tous les écrans", key: .showOnAllDisplays)
            }
            Section("Modules") {
                Defaults.Toggle("Sessions Claude Code", key: .moduleSessions)
                Defaults.Toggle("Usage et quotas", key: .moduleUsage)
                Defaults.Toggle("Chat dans la notch", key: .moduleChat)
                Defaults.Toggle("Outils d'écran", key: .moduleScreenTools)
            }
            Section("Mode enregistrement") {
                KeyboardShortcuts.Recorder("Raccourci", name: .toggleRecordingMode) { _ in screenTools.syncHotkeys() }
                Toggle("Mode enregistrement actif", isOn: Binding(get: { recording.isOn }, set: { recording.set($0) }))
                Text("La notch et le chat disparaissent de la capture d'écran. Les overlays des outils d'écran restent visibles.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ScreenToolsSection(module: screenTools)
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
        .frame(minWidth: 480, minHeight: 520)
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

/// Outils d'écran : raccourcis, spotlight, zoom, dessin.
private struct ScreenToolsSection: View {
    @ObservedObject var module: ScreenToolsModule
    @Default(.moduleScreenTools) private var enabled

    private static let labels: [(ScreenToolAction, String)] = [
        (.toggleSpotlight, "Spotlight"), (.toggleZoom, "Zoom"), (.toggleDraw, "Dessin"), (.deactivate, "Tout désactiver"),
    ]

    var body: some View {
        Section("Outils d'écran") {
            if !enabled {
                Text("Module désactivé.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Self.labels, id: \.0) { action, label in
                VStack(alignment: .leading, spacing: 2) {
                    KeyboardShortcuts.Recorder(label, name: module.shortcutName(for: action)) { _ in module.syncHotkeys() }
                    if module.unavailable.contains(action) {
                        Text("Raccourci vide, en conflit ou refusé par le système.")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            if let error = module.lastError { Text(error).font(.caption).foregroundStyle(.orange) }

            Slider(value: $module.settings.spotlight.radius, in: 30...600, step: 10) {
                Text("Spotlight, rayon : \(Int(module.settings.spotlight.radius)) pt")
            }
            Slider(value: $module.settings.spotlight.opacity, in: 0.05...0.95, step: 0.05) {
                Text("Spotlight, opacité : \(Int(module.settings.spotlight.opacity * 100)) %")
            }
            Slider(value: $module.settings.zoom.factor, in: 1.25...8, step: 0.25) {
                Text("Zoom, facteur : ×\(module.settings.zoom.factor, specifier: "%.2f")")
            }
            Slider(value: $module.settings.zoom.lensSize, in: 120...800, step: 20) {
                Text("Zoom, taille de la loupe : \(Int(module.settings.zoom.lensSize)) pt")
            }
            Toggle("Loupe circulaire", isOn: $module.settings.zoom.circular)

            Picker("Dessin, outil", selection: $module.settings.draw.kind) {
                ForEach(DrawKind.allCases, id: \.self) { Text(Self.kindLabel($0)).tag($0) }
            }
            HStack {
                Text("Dessin, couleur")
                Spacer()
                ForEach(RGBA.palette, id: \.self) { color in
                    Circle().fill(Color(.sRGB, red: color.r, green: color.g, blue: color.b))
                        .frame(width: 18, height: 18)
                        .overlay(Circle().stroke(Color.primary.opacity(module.settings.draw.color == color ? 0.9 : 0.2), lineWidth: module.settings.draw.color == color ? 2 : 1))
                        .onTapGesture { module.settings.draw.color = color }
                }
            }
            Slider(value: $module.settings.draw.lineWidth, in: 1...40, step: 1) {
                Text("Dessin, épaisseur : \(Int(module.settings.draw.lineWidth)) pt")
            }
        }
    }

    static func kindLabel(_ kind: DrawKind) -> String {
        switch kind {
        case .pen: return "Stylo"
        case .highlighter: return "Surligneur"
        case .arrow: return "Flèche"
        case .rectangle: return "Rectangle"
        }
    }
}
