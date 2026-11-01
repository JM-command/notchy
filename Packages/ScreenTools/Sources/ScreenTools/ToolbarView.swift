import AppKit
import Combine
import SwiftUI
import ScreenToolsCore

/// État observable de la barre d'outils, alimenté par le contrôleur.
@MainActor
final class ToolbarState: ObservableObject {
    @Published var settings = ScreenToolsSettings()
    @Published var activeTool: ScreenTool?
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var whiteboard = false
    weak var controller: ScreenToolsController?
}

extension RGBA {
    var swiftUIColor: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}

extension ShapeKind {
    var label: String {
        switch self {
        case .circle: return "Cercle"
        case .rectangle: return "Rectangle"
        case .rhombus: return "Losange"
        case .squircle: return "Squircle"
        }
    }
    var symbol: String {
        switch self {
        case .circle: return "circle"
        case .rectangle: return "rectangle"
        case .rhombus: return "diamond"
        case .squircle: return "app"
        }
    }
}

extension DrawKind {
    var label: String {
        switch self {
        case .pen: return "Main levée (F)"
        case .highlighter: return "Surligneur (H)"
        case .arrow: return "Flèche (A)"
        case .line: return "Ligne (L)"
        case .rectangle: return "Rectangle (R)"
        case .ellipse: return "Cercle (C)"
        case .text: return "Texte (T)"
        case .eraser: return "Gomme (E)"
        }
    }
    var symbol: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .text: return "textformat"
        case .eraser: return "eraser"
        }
    }
}

extension ScreenTool {
    var label: String {
        switch self {
        case .spotlight: return "Projecteur"
        case .zoom: return "Zoom"
        case .draw: return "Dessin"
        case .highlight: return "Curseur"
        }
    }
    var symbol: String {
        switch self {
        case .spotlight: return "circle.lefthalf.filled.inverse"
        case .zoom: return "plus.magnifyingglass"
        case .draw: return "pencil.and.scribble"
        case .highlight: return "cursorarrow.rays"
        }
    }
}

struct ToolbarView: View {
    @ObservedObject var state: ToolbarState

    private var s: ScreenToolsSettings { state.settings }
    private var c: ScreenToolsController? { state.controller }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "circle.grid.2x3.fill")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.35)).help("Déplacer la barre")
            ForEach(ScreenTool.allCases, id: \.self) { tool in
                IconButton(symbol: tool.symbol, help: tool.label, active: state.activeTool == tool) { c?.activate(tool) }
            }
            divider
            switch state.activeTool {
            case .draw: drawControls
            case .spotlight: spotlightControls
            case .zoom: zoomControls
            case .highlight: highlightControls
            case nil: EmptyView()
            }
            divider
            IconButton(symbol: "xmark", help: "Fermer (Échap)", active: false, size: 11) { c?.deactivate() }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.78)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.12), lineWidth: 1))
        .environment(\.colorScheme, .dark)
        .fixedSize()
        .padding(6)
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 20)
    }

    // MARK: - Dessin

    @ViewBuilder private var drawControls: some View {
        ForEach(Array(s.draw.favorites.enumerated()), id: \.offset) { i, color in
            ColorDot(color: color, selected: s.draw.color == color) { c?.pickFavorite(i) }
        }
        ColorDot(color: s.draw.color, selected: false, ring: true) { c?.presentColorPanel() }
            .help("Couleur libre")
        IconButton(symbol: "dice", help: "Couleur aléatoire (6)", active: false) { c?.randomizeDrawColor() }
        divider
        ForEach(DrawKind.allCases, id: \.self) { kind in
            IconButton(symbol: kind.symbol, help: kind.label, active: s.draw.kind == kind) { c?.setDrawKind(kind) }
        }
        divider
        Menu {
            ForEach([1.0, 2, 4, 8, 14, 24, 40], id: \.self) { w in
                Button("\(Int(w)) pt") { c?.setDrawLineWidth(w) }
            }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(.white).frame(width: min(max(s.draw.lineWidth, 3), 16), height: min(max(s.draw.lineWidth, 3), 16))
                    .frame(width: 18, height: 18)
                Text("\(Int(s.draw.lineWidth))").font(.system(size: 11, weight: .medium).monospacedDigit())
            }
        }
        .menuStyle(.borderlessButton).fixedSize().help("Épaisseur ([ et ])")
        MiniSlider(value: Binding(get: { s.draw.opacity }, set: { c?.setDrawOpacity($0) }), range: 0.1...1, width: 56)
            .help("Opacité")
        IconButton(symbol: "drop.fill", help: "Remplir rectangle et cercle (⌥)", active: s.draw.filled) { c?.toggleFill() }
        divider
        IconButton(symbol: "arrow.uturn.backward", help: "Annuler (⌘Z)", active: false, enabled: state.canUndo) { c?.undoDrawing() }
        IconButton(symbol: "arrow.uturn.forward", help: "Rétablir (⇧⌘Z)", active: false, enabled: state.canRedo) { c?.redoDrawing() }
        IconButton(symbol: "trash", help: "Tout effacer (Suppr)", active: false) { c?.clearDrawing() }
        IconButton(symbol: "rectangle.inset.filled", help: "Tableau blanc (W)", active: state.whiteboard) { c?.toggleWhiteboard() }
    }

    // MARK: - Autres outils

    @ViewBuilder private var spotlightControls: some View {
        ShapeMenu(shape: s.spotlight.shape) { k in c?.updateSettings { $0.spotlight.shape = k } }
        LabeledSlider(symbol: "arrow.up.left.and.arrow.down.right", value: Binding(get: { s.spotlight.radius }, set: { v in c?.updateSettings { $0.spotlight.radius = v } }), range: 30...600)
        LabeledSlider(symbol: "circle.lefthalf.filled", value: Binding(get: { s.spotlight.opacity }, set: { v in c?.updateSettings { $0.spotlight.opacity = v } }), range: 0.05...0.95)
        ColorDot(color: s.spotlight.color, selected: false, ring: true) { c?.presentColorPanel(for: .spotlight) }.help("Couleur de l'assombrissement")
    }

    @ViewBuilder private var zoomControls: some View {
        ShapeMenu(shape: s.zoom.shape) { k in c?.updateSettings { $0.zoom.shape = k } }
        LabeledSlider(symbol: "plus.magnifyingglass", value: Binding(get: { s.zoom.factor }, set: { v in c?.updateSettings { $0.zoom.factor = v } }), range: ZoomGeometry.minFactor...ZoomGeometry.maxFactor)
        LabeledSlider(symbol: "arrow.up.left.and.arrow.down.right", value: Binding(get: { s.zoom.lensSize }, set: { v in c?.updateSettings { $0.zoom.lensSize = v } }), range: 120...800)
        ColorDot(color: s.zoom.borderColor, selected: false, ring: true) { c?.presentColorPanel(for: .zoom) }.help("Couleur de la bordure")
        Text("⌥ + molette").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
    }

    @ViewBuilder private var highlightControls: some View {
        ShapeMenu(shape: s.highlight.shape) { k in c?.updateSettings { $0.highlight.shape = k } }
        LabeledSlider(symbol: "arrow.up.left.and.arrow.down.right", value: Binding(get: { s.highlight.size }, set: { v in c?.updateSettings { $0.highlight.size = v } }), range: 20...300)
        LabeledSlider(symbol: "circle.lefthalf.filled", value: Binding(get: { s.highlight.opacity }, set: { v in c?.updateSettings { $0.highlight.opacity = v } }), range: 0.05...0.9)
        ColorDot(color: s.highlight.color, selected: false, ring: true) { c?.presentColorPanel(for: .highlight) }.help("Couleur du halo")
        IconButton(symbol: "hand.tap", help: "Visible seulement au clic", active: s.highlight.showOnlyOnClick) { c?.updateSettings { $0.highlight.showOnlyOnClick.toggle() } }
        IconButton(symbol: "waveform.circle", help: "Anneau animé au clic", active: s.highlight.clickAnimation) { c?.updateSettings { $0.highlight.clickAnimation.toggle() } }
    }
}

// MARK: - Composants

private struct IconButton: View {
    let symbol: String
    let help: String
    let active: Bool
    var enabled = true
    var size: CGFloat = 13
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(active ? Color.white : Color.white.opacity(enabled ? 0.75 : 0.28))
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? Color.white.opacity(0.22) : (hover && enabled ? Color.white.opacity(0.1) : .clear))
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hover = $0 }
        .help(help)
    }
}

private struct ColorDot: View {
    let color: RGBA
    let selected: Bool
    var ring = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(color.swiftUIColor).frame(width: 16, height: 16)
                if ring { Circle().stroke(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center), lineWidth: 2).frame(width: 21, height: 21) }
                if selected { Circle().stroke(.white, lineWidth: 2).frame(width: 22, height: 22) }
            }
            .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
    }
}

private struct MiniSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let width: CGFloat
    var body: some View {
        Slider(value: $value, in: range).controlSize(.mini).frame(width: width)
    }
}

private struct LabeledSlider: View {
    let symbol: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            MiniSlider(value: $value, range: range, width: 80)
        }
    }
}

private struct ShapeMenu: View {
    let shape: ShapeKind
    let pick: (ShapeKind) -> Void
    var body: some View {
        Menu {
            ForEach(ShapeKind.allCases, id: \.self) { k in
                Button { pick(k) } label: { Label(k.label, systemImage: k.symbol) }
            }
        } label: {
            Image(systemName: shape.symbol).font(.system(size: 13, weight: .medium))
        }
        .menuStyle(.borderlessButton).fixedSize().help("Forme")
    }
}

// MARK: - Fenêtre

final class ToolbarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ToolbarController {
    private var panel: ToolbarPanel?
    private let state: ToolbarState
    private var observer: AnyCancellable?
    /// Position choisie par l'utilisateur (coin haut gauche), conservée entre deux affichages.
    private var topLeft: NSPoint?

    init(state: ToolbarState) { self.state = state }

    var isShown: Bool { panel?.isVisible == true }

    func show() {
        let p = panel ?? makePanel()
        panel = p
        resize()
        p.orderFrontRegardless()
    }

    func hide() {
        if let p = panel { topLeft = NSPoint(x: p.frame.minX, y: p.frame.maxY) }
        panel?.orderOut(nil)
    }

    func describe() -> String { panel.map { "barre d'outils frame=\(NSStringFromRect($0.frame)) visible=\($0.isVisible)" } ?? "barre d'outils absente" }

    private func makePanel() -> ToolbarPanel {
        let p = ToolbarPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 60),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        p.sharingType = .readOnly
        let host = NSHostingView(rootView: ToolbarView(state: state))
        p.contentView = host
        observer = state.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.resize() } }
        }
        return p
    }

    /// Ajuste la taille au contenu en gardant le coin haut gauche.
    private func resize() {
        guard let p = panel, let host = p.contentView as? NSHostingView<ToolbarView> else { return }
        let size = host.fittingSize
        let origin: NSPoint
        if p.isVisible {
            origin = NSPoint(x: p.frame.minX, y: p.frame.maxY)
        } else if let t = topLeft {
            origin = t
        } else {
            let screen = NSScreen.main ?? NSScreen.screens[0]
            origin = NSPoint(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.maxY - 4)
        }
        p.setFrame(NSRect(x: origin.x, y: origin.y - size.height, width: size.width, height: size.height), display: true)
    }
}
