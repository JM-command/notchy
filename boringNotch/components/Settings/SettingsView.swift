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
