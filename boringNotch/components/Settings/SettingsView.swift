//
//  SettingsView.swift
//  boringNotch
//
//  Réglages minimaux de Notchy.
//

import Defaults
import LaunchAtLogin
import SwiftUI

struct SettingsView: View {
    @Default(.menubarIcon) var menubarIcon
    @Default(.openNotchOnHover) var openNotchOnHover
    @Default(.minimumHoverDuration) var minimumHoverDuration
    @Default(.enableHaptics) var enableHaptics
    @Default(.showOnAllDisplays) var showOnAllDisplays
    @Default(.enableShadow) var enableShadow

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
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 420)
    }
}
