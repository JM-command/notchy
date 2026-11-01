//
//  ScreenToolsSection.swift
//  boringNotch
//
//  Section de Réglages isolée (Notchy).
//

import Defaults
import KeyboardShortcuts
import ScreenToolsCore
import SwiftUI

/// Outils d'écran : raccourcis, spotlight, zoom, dessin.
struct ScreenToolsSection: View {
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
