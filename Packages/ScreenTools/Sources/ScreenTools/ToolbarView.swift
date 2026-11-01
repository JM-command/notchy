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
    @Published var expanded = false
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

    /// Outils de la rangée principale, dans l'ordre de la barre de référence.
    private let mainKinds: [DrawKind] = [.pen, .arrow, .rectangle, .ellipse, .text]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            mainRow
            if state.expanded {
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.horizontal, 14)
                optionsRow.padding(.horizontal, 16).padding(.vertical, 10)
                    .transition(.opacity)
            }
        }
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.92)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
        .overlay(alignment: .topTrailing) { closeButton.offset(x: 9, y: -9) }
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.15), value: state.expanded)
        .fixedSize()
        .padding(.top, 14).padding(.leading, 8).padding(.trailing, 16).padding(.bottom, 14)
    }

    private var mainRow: some View {
        HStack(spacing: 0) {
            Grip().padding(.leading, 10).padding(.trailing, 10).help("Déplacer la barre")
            if state.activeTool == .draw || state.activeTool == nil {
                ForEach(Array(s.draw.favorites.enumerated()), id: \.offset) { i, color in
                    ColorDot(color: color, selected: state.activeTool == .draw && s.draw.color == color) { c?.pickFavorite(i) }
                }
                GlyphButton(glyph: .shuffle, help: "Couleur aléatoire (6)", active: false) { c?.randomizeDrawColor() }
                divider
                ForEach(mainKinds, id: \.self) { kind in
                    GlyphButton(glyph: kind.glyph, help: kind.label, active: state.activeTool == .draw && s.draw.kind == kind) {
                        c?.activate(.draw); c?.setDrawKind(kind)
                    }
                }
                divider
                GlyphButton(glyph: .eraser, help: DrawKind.eraser.label, active: state.activeTool == .draw && s.draw.kind == .eraser) {
                    c?.activate(.draw); c?.setDrawKind(.eraser)
                }
            } else {
                switch state.activeTool {
                case .spotlight: spotlightControls
                case .zoom: zoomControls
                case .highlight: highlightControls
                default: EmptyView()
                }
            }
            divider
            GlyphButton(glyph: .options, help: "Plus d'options", active: state.expanded) { state.expanded.toggle() }
                .padding(.trailing, 8)
        }
        .padding(.vertical, 9)
    }

    private var closeButton: some View {
        Button { c?.deactivate() } label: {
            ZStack {
                Circle().fill(Color(white: 0.12))
                Circle().stroke(.white.opacity(0.45), lineWidth: 1)
                Image(systemName: "xmark").font(.system(size: 6, weight: .bold)).foregroundStyle(.white.opacity(0.75))
            }
            .frame(width: 15, height: 15)
        }
        .buttonStyle(.plain).help("Fermer (Échap)")
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 14).padding(.horizontal, 10)
    }

    // MARK: - Second niveau

    private var optionsRow: some View {
        HStack(spacing: 10) {
            ForEach(ScreenTool.allCases, id: \.self) { tool in
                IconButton(symbol: tool.symbol, help: tool.label, active: state.activeTool == tool) { c?.activate(tool) }
            }
            Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 18)
            if state.activeTool == .draw || state.activeTool == nil { drawOptions }
        }
    }

    @ViewBuilder private var drawOptions: some View {
        IconButton(symbol: DrawKind.highlighter.symbol, help: DrawKind.highlighter.label, active: s.draw.kind == .highlighter) { c?.setDrawKind(.highlighter) }
        IconButton(symbol: DrawKind.line.symbol, help: DrawKind.line.label, active: s.draw.kind == .line) { c?.setDrawKind(.line) }
        ColorDot(color: s.draw.color, selected: false, ring: true) { c?.presentColorPanel() }.help("Couleur libre")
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

enum Glyph { case pen, arrow, rectangle, ellipse, text, eraser, shuffle, options }

extension DrawKind {
    var glyph: Glyph {
        switch self {
        case .pen, .highlighter: return .pen
        case .arrow, .line: return .arrow
        case .rectangle: return .rectangle
        case .ellipse: return .ellipse
        case .text: return .text
        case .eraser: return .eraser
        }
    }
}

/// Icônes fines tracées à la main, même épaisseur de trait partout.
private struct GlyphShape: Shape {
    let glyph: Glyph
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        switch glyph {
        case .pen:
            p.move(to: pt(0.08, 0.78))
            p.addCurve(to: pt(0.5, 0.5), control1: pt(0.4, 0.8), control2: pt(0.35, 0.5))
            p.addCurve(to: pt(0.92, 0.22), control1: pt(0.65, 0.5), control2: pt(0.6, 0.22))
        case .arrow:
            p.move(to: pt(0.88, 0.12)); p.addLine(to: pt(0.12, 0.88))
            p.move(to: pt(0.12, 0.88)); p.addLine(to: pt(0.12, 0.45))
            p.move(to: pt(0.12, 0.88)); p.addLine(to: pt(0.55, 0.88))
        case .rectangle:
            p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + h * 0.12, width: w, height: h * 0.76), cornerSize: CGSize(width: 2, height: 2))
        case .ellipse:
            p.addEllipse(in: r)
        case .text:
            p.move(to: pt(0.08, 0.1)); p.addLine(to: pt(0.92, 0.1))
            p.move(to: pt(0.5, 0.1)); p.addLine(to: pt(0.5, 0.92))
        case .eraser:
            p.move(to: pt(0.15, 0.62)); p.addLine(to: pt(0.55, 0.12)); p.addLine(to: pt(0.92, 0.42)); p.addLine(to: pt(0.52, 0.92))
            p.addLine(to: pt(0.3, 0.92)); p.addLine(to: pt(0.15, 0.62))
            p.move(to: pt(0.34, 0.37)); p.addLine(to: pt(0.72, 0.67))
        case .shuffle:
            p.move(to: pt(0.0, 0.28)); p.addCurve(to: pt(0.5, 0.5), control1: pt(0.3, 0.28), control2: pt(0.3, 0.5))
            p.addCurve(to: pt(0.82, 0.74), control1: pt(0.65, 0.5), control2: pt(0.65, 0.74))
            p.move(to: pt(0.0, 0.74)); p.addCurve(to: pt(0.5, 0.5), control1: pt(0.3, 0.74), control2: pt(0.3, 0.5))
            p.addCurve(to: pt(0.82, 0.28), control1: pt(0.65, 0.5), control2: pt(0.65, 0.28))
            p.move(to: pt(0.7, 0.12)); p.addLine(to: pt(0.92, 0.28)); p.addLine(to: pt(0.7, 0.44))
            p.move(to: pt(0.7, 0.58)); p.addLine(to: pt(0.92, 0.74)); p.addLine(to: pt(0.7, 0.9))
        case .options:
            for i in 0..<3 { p.addEllipse(in: CGRect(x: r.minX + w * (0.1 + 0.32 * CGFloat(i)), y: r.midY - 1.2, width: 2.4, height: 2.4)) }
        }
        return p
    }
}

private struct GlyphButton: View {
    let glyph: Glyph
    let help: String
    let active: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            GlyphShape(glyph: glyph)
                .stroke(Color.white.opacity(active ? 1 : (hover ? 0.95 : 0.78)),
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                .frame(width: glyph == .options ? 14 : 16, height: 16)
                .frame(width: 30, height: 28)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(active ? Color.white.opacity(0.16) : (hover ? Color.white.opacity(0.08) : .clear)))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { hover = h } }
        .help(help)
    }
}

private struct Grip: View {
    var body: some View {
        VStack(spacing: 2.5) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 2.5) {
                    Circle().frame(width: 3, height: 3); Circle().frame(width: 3, height: 3)
                }
            }
        }
        .foregroundStyle(.white.opacity(0.4))
    }
}

private struct ColorDot: View {
    let color: RGBA
    let selected: Bool
    var ring = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(color.swiftUIColor).frame(width: 17, height: 17)
                    .scaleEffect(hover ? 1.08 : 1)
                if ring { Circle().stroke(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center), lineWidth: 2).frame(width: 21, height: 21) }
                if selected { Circle().stroke(.white, lineWidth: 2).frame(width: 23, height: 23) }
            }
            .frame(width: 30, height: 28)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { hover = h } }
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
