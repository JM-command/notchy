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
        (.toggleSpotlight, "Projecteur"), (.toggleZoom, "Zoom"), (.toggleDraw, "Dessin"),
        (.toggleHighlight, "Surligner le curseur"), (.deactivate, "Tout désactiver"),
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
            Toggle("Barre d'outils flottante (Tab pour la masquer en dessin)", isOn: $module.settings.toolbarVisible)
        }

        Section("Outils d'écran : projecteur") {
            shapePicker("Forme", $module.settings.spotlight.shape)
            Slider(value: $module.settings.spotlight.radius, in: 30...600, step: 10) {
                Text("Rayon : \(Int(module.settings.spotlight.radius)) pt")
            }
            Slider(value: $module.settings.spotlight.opacity, in: 0.05...0.95, step: 0.05) {
                Text("Opacité : \(Int(module.settings.spotlight.opacity * 100)) %")
            }
            Slider(value: $module.settings.spotlight.feather, in: 0...200, step: 5) {
                Text("Bord adouci : \(Int(module.settings.spotlight.feather)) pt")
            }
            colorRow("Couleur", $module.settings.spotlight.color)
        }

        Section("Outils d'écran : zoom") {
            shapePicker("Forme de la loupe", $module.settings.zoom.shape)
            Slider(value: $module.settings.zoom.factor, in: 1.25...8, step: 0.25) {
                Text("Facteur : ×\(module.settings.zoom.factor, specifier: "%.2f") (Option + molette)")
            }
            Slider(value: $module.settings.zoom.wheelStep, in: 0.05...1, step: 0.05) {
                Text("Pas par cran de molette : \(module.settings.zoom.wheelStep, specifier: "%.2f")")
            }
            Slider(value: $module.settings.zoom.lensSize, in: 120...800, step: 20) {
                Text("Taille de la loupe : \(Int(module.settings.zoom.lensSize)) pt")
            }
            Slider(value: $module.settings.zoom.borderWidth, in: 0...12, step: 1) {
                Text("Bordure : \(Int(module.settings.zoom.borderWidth)) pt")
            }
            colorRow("Couleur de la bordure", $module.settings.zoom.borderColor)
        }

        Section("Outils d'écran : curseur") {
            shapePicker("Forme", $module.settings.highlight.shape)
            Slider(value: $module.settings.highlight.size, in: 20...300, step: 5) {
                Text("Taille : \(Int(module.settings.highlight.size)) pt")
            }
            Slider(value: $module.settings.highlight.opacity, in: 0.05...0.9, step: 0.05) {
                Text("Opacité : \(Int(module.settings.highlight.opacity * 100)) %")
            }
            colorRow("Couleur", $module.settings.highlight.color)
            Toggle("Visible seulement pendant un clic", isOn: $module.settings.highlight.showOnlyOnClick)
            Toggle("Anneau animé au clic", isOn: $module.settings.highlight.clickAnimation)
        }

        Section("Outils d'écran : dessin") {
            Picker("Outil", selection: $module.settings.draw.kind) {
                ForEach(DrawKind.allCases, id: \.self) { Text(Self.kindLabel($0)).tag($0) }
            }
            colorRow("Couleur", $module.settings.draw.color)
            VStack(alignment: .leading, spacing: 4) {
                Text("Couleurs favorites (touches 1 à 5, 6 = aléatoire)")
                HStack {
                    ForEach(0..<5, id: \.self) { i in
                        ColorPicker("", selection: favoriteBinding(i), supportsOpacity: false).labelsHidden()
                    }
                }
            }
            Slider(value: $module.settings.draw.lineWidth, in: 1...50, step: 1) {
                Text("Épaisseur : \(Int(module.settings.draw.lineWidth)) pt")
            }
            Slider(value: $module.settings.draw.opacity, in: 0.1...1, step: 0.05) {
                Text("Opacité : \(Int(module.settings.draw.opacity * 100)) %")
            }
            Toggle("Remplir rectangles et cercles (Option pendant le tracé)", isOn: $module.settings.draw.filled)
            Slider(value: $module.settings.draw.fontSize, in: 12...160, step: 2) {
                Text("Taille du texte : \(Int(module.settings.draw.fontSize)) pt")
            }
            colorRow("Couleur du tableau blanc (W)", $module.settings.draw.whiteboardColor)
            Slider(value: $module.settings.draw.autoEraseSeconds, in: 0...30, step: 1) {
                Text(module.settings.draw.autoEraseSeconds == 0
                     ? "Effacement automatique : désactivé"
                     : "Effacement automatique après \(Int(module.settings.draw.autoEraseSeconds)) s")
            }
        }
    }

    // MARK: - Briques

    private func shapePicker(_ title: String, _ binding: Binding<ShapeKind>) -> some View {
        Picker(title, selection: binding) {
            ForEach(ShapeKind.allCases, id: \.self) { Text(Self.shapeLabel($0)).tag($0) }
        }
    }

    private func colorRow(_ title: String, _ binding: Binding<RGBA>) -> some View {
        ColorPicker(title, selection: Binding(
            get: { Color(.sRGB, red: binding.wrappedValue.r, green: binding.wrappedValue.g, blue: binding.wrappedValue.b) },
            set: { binding.wrappedValue = Self.rgba($0) }
        ), supportsOpacity: false)
    }

    private func favoriteBinding(_ i: Int) -> Binding<Color> {
        Binding(
            get: { let c = module.settings.draw.favorites[i]; return Color(.sRGB, red: c.r, green: c.g, blue: c.b) },
            set: { module.settings.draw.favorites[i] = Self.rgba($0) }
        )
    }

    private static func rgba(_ color: Color) -> RGBA {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .red
        return RGBA(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }

    static func shapeLabel(_ shape: ShapeKind) -> String {
        switch shape {
        case .circle: return "Cercle"
        case .rectangle: return "Rectangle"
        case .rhombus: return "Losange"
        case .squircle: return "Squircle"
        }
    }

    static func kindLabel(_ kind: DrawKind) -> String {
        switch kind {
        case .pen: return "Main levée"
        case .highlighter: return "Surligneur"
        case .arrow: return "Flèche"
        case .line: return "Ligne"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Cercle"
        case .text: return "Texte"
        case .eraser: return "Gomme"
        }
    }
}
