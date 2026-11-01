import AppKit
import ScreenToolsCore

public enum ScreenTool: String, CaseIterable, Sendable {
    case spotlight, zoom, draw, highlight
}

/// API unique des outils d'écran : activer, désactiver, basculer, régler, dessiner.
/// Un seul outil actif à la fois ; passer d'un outil à l'autre remplace le contenu des fenêtres existantes.
@MainActor
public final class ScreenToolsController {
    public var settings: ScreenToolsSettings {
        didSet {
            settings = settings.clamped()
            ui.settings = settings
            overlays.settingsChanged()
            if hotkeysInstalled && settings.hotkeys != oldValue.hotkeys { installHotkeys() }
        }
    }

    public private(set) var activeTool: ScreenTool?
    public var onActiveToolChange: ((ScreenTool?) -> Void)?
    public var onError: ((String) -> Void)?

    /// Traits du mode dessin. Effacé quand on quitte le dessin.
    public internal(set) var drawModel = DrawingModel() {
        didSet {
            overlays.surfaces.forEach { ($0.content as? DrawContent)?.needsDisplay = true }
            ui.canUndo = drawModel.canUndo
            ui.canRedo = drawModel.canRedo
        }
    }

    /// Fond uni (tableau blanc) à la place de l'écran.
    public private(set) var whiteboard = false {
        didSet { ui.whiteboard = whiteboard; overlays.settingsChanged() }
    }

    let ui = ToolbarState()
    private lazy var toolbar = ToolbarController(state: ui)
    private let colorPanel = ColorPanelBridge()
    private var strokeCounter = 0

    private let overlays = OverlayManager()
    private let hotkeys = Hotkeys()
    private var hotkeysInstalled = false
    private static let escapeID = "draw-escape"

    public init(settings: ScreenToolsSettings = ScreenToolsSettings()) {
        self.settings = settings.clamped()
        ui.settings = self.settings
        ui.controller = self
        overlays.onTab = { [weak self] in self?.toggleToolbar() }
        overlays.onOptionScroll = { [weak self] clicks in self?.wheelZoom(clicks) }
    }

    // MARK: - Outils

    public func isActive(_ tool: ScreenTool) -> Bool { activeTool == tool }

    public func toggle(_ tool: ScreenTool) {
        if activeTool == tool { deactivate() } else { activate(tool) }
    }

    public func activate(_ tool: ScreenTool) {
        guard activeTool != tool else { return }
        if tool == .zoom, !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            onError?("Zoom: permission Enregistrement d'écran manquante. Autoriser l'app dans Réglages Système puis relancer.")
            return
        }
        let wasDrawing = activeTool == .draw
        activeTool = tool
        ui.activeTool = tool
        if wasDrawing { leaveDrawing() }

        switch tool {
        case .spotlight:
            overlays.show(interactive: false) { [weak self] _ in
                SpotlightContent(settings: { self?.settings.spotlight ?? SpotlightSettings() })
            }
        case .zoom:
            overlays.show(interactive: false) { [weak self] screen in
                ZoomContent(screen: screen, settings: { self?.settings.zoom ?? ZoomSettings() },
                            onError: { self?.onError?($0) })
            }
        case .highlight:
            overlays.show(interactive: false) { [weak self] _ in
                HighlightContent(settings: { self?.settings.highlight ?? HighlightSettings() })
            }
        case .draw:
            overlays.show(interactive: true) { [weak self] screen in
                DrawContent(screen: screen, controller: self!)
            }
            // Filet de sécurité si la fenêtre ne reçoit pas le clavier : Échap global tant qu'on dessine.
            hotkeys.set(Self.escapeID, Shortcut(keyCode: 53, modifiers: 0)) { [weak self] in self?.deactivate() }
        }
        if settings.toolbarVisible { toolbar.show() }
        onActiveToolChange?(tool)
    }

    public func deactivate() {
        guard activeTool != nil else { return }
        if activeTool == .draw { leaveDrawing() }
        activeTool = nil
        ui.activeTool = nil
        toolbar.hide()
        NSColorPanel.shared.orderOut(nil)
        overlays.hide()
        onActiveToolChange?(nil)
    }

    private func leaveDrawing() {
        hotkeys.remove(Self.escapeID)
        drawModel = DrawingModel()
        whiteboard = false
    }

    // MARK: - Raccourcis globaux

    /// Enregistre les raccourcis de `settings.hotkeys`. Retourne, par action, si le système a accepté.
    @discardableResult
    public func installHotkeys() -> [ScreenToolAction: Bool] {
        hotkeys.removeAll()
        if activeTool == .draw {
            hotkeys.set(Self.escapeID, Shortcut(keyCode: 53, modifiers: 0)) { [weak self] in self?.deactivate() }
        }
        hotkeysInstalled = true
        var result: [ScreenToolAction: Bool] = [:]
        let conflicting = Set(settings.hotkeys.conflicts().flatMap { [$0.0, $0.1] })
        for (action, shortcut) in settings.hotkeys.bindings {
            guard shortcut.isValid, !conflicting.contains(action) else { result[action] = false; continue }
            result[action] = hotkeys.set("action-\(action.rawValue)", shortcut) { [weak self] in self?.perform(action) }
        }
        return result
    }

    public func removeHotkeys() {
        hotkeys.removeAll()
        hotkeysInstalled = false
    }

    public func perform(_ action: ScreenToolAction) {
        switch action {
        case .toggleSpotlight: toggle(.spotlight)
        case .toggleZoom: toggle(.zoom)
        case .toggleDraw: toggle(.draw)
        case .toggleHighlight: toggle(.highlight)
        case .deactivate: deactivate()
        }
    }

    // MARK: - Barre d'outils

    public func toggleToolbar() {
        settings.toolbarVisible.toggle()
        if activeTool != nil { if settings.toolbarVisible { toolbar.show() } else { toolbar.hide() } }
    }

    /// Modifie les réglages depuis la barre d'outils.
    func updateSettings(_ change: (inout ScreenToolsSettings) -> Void) {
        var s = settings
        change(&s)
        settings = s
    }

    private func wheelZoom(_ clicks: Int) {
        guard activeTool == .zoom else { return }
        settings.zoom.factor = ZoomGeometry.steppedFactor(settings.zoom.factor, clicks: clicks, step: settings.zoom.wheelStep)
    }

    /// Ouvre le sélecteur de couleur système au-dessus des overlays, pour la cible demandée.
    enum ColorTarget { case draw, spotlight, zoom, highlight }

    func presentColorPanel(for target: ColorTarget = .draw) {
        let current: RGBA
        switch target {
        case .draw: current = settings.draw.color
        case .spotlight: current = settings.spotlight.color
        case .zoom: current = settings.zoom.borderColor
        case .highlight: current = settings.highlight.color
        }
        colorPanel.present(initial: current) { [weak self] rgba in
            guard let self else { return }
            switch target {
            case .draw: self.setDrawColor(rgba)
            case .spotlight: self.settings.spotlight.color = rgba
            case .zoom: self.settings.zoom.borderColor = rgba
            case .highlight: self.settings.highlight.color = rgba
            }
        }
    }

    // MARK: - Dessin

    public func setDrawKind(_ kind: DrawKind) { settings.draw.kind = kind }
    public func setDrawColor(_ color: RGBA) {
        settings.draw.color = color
        if settings.draw.kind == .eraser { settings.draw.kind = .pen }
    }
    public func setDrawLineWidth(_ width: Double) { settings.draw.lineWidth = width }
    public func setDrawOpacity(_ opacity: Double) { settings.draw.opacity = opacity }
    public func toggleFill() { settings.draw.filled.toggle() }

    /// Couleur favorite `index` (0 à 4), touches 1 à 5.
    public func pickFavorite(_ index: Int) {
        guard settings.draw.favorites.indices.contains(index) else { return }
        setDrawColor(settings.draw.favorites[index])
    }

    public func randomizeDrawColor() {
        var g = SystemRandomNumberGenerator()
        setDrawColor(RGBA.random(using: &g))
    }

    public func toggleWhiteboard() { whiteboard.toggle() }

    /// Passe à l'épaisseur prédéfinie suivante (+1) ou précédente (-1).
    public func stepDrawWidth(_ delta: Int) {
        let presets = DrawSettings.widthPresets
        let current = presets.enumerated().min { abs($0.element - settings.draw.lineWidth) < abs($1.element - settings.draw.lineWidth) }?.offset ?? 1
        settings.draw.lineWidth = presets[min(max(current + delta, 0), presets.count - 1)]
    }

    public func undoDrawing() { drawModel.undo() }
    public func redoDrawing() { drawModel.redo() }
    public func clearDrawing() { drawModel.clear() }

    func beginStroke(at p: CGPoint, surface: UInt32, filled: Bool = false) {
        let d = settings.draw
        strokeCounter += 1
        drawModel.beginStroke(kind: d.kind, color: d.color.withAlpha(d.opacity), width: d.lineWidth, at: p,
                              surface: surface, filled: filled || d.filled)
    }
    func extendStroke(to p: CGPoint, constrain: Bool = false) { drawModel.extendStroke(to: p, constrain: constrain) }
    func endStroke() {
        drawModel.endStroke()
        scheduleAutoErase()
    }
    func erase(at p: CGPoint, surface: UInt32) { drawModel.erase(at: p, surface: surface) }
    func addText(_ text: String, at p: CGPoint, surface: UInt32) {
        let d = settings.draw
        if drawModel.addText(text, at: p, color: d.color, fontSize: d.fontSize, surface: surface) { scheduleAutoErase() }
    }

    /// Efface tout `autoEraseSeconds` après le dernier trait, si rien n'a été tracé entre-temps.
    private func scheduleAutoErase() {
        let delay = settings.draw.autoEraseSeconds
        guard delay > 0 else { return }
        strokeCounter += 1
        let mark = strokeCounter
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.strokeCounter == mark, self.activeTool == .draw else { return }
                self.drawModel.clear()
            }
        }
    }

    /// Trace quelques formes d'exemple (vérification visuelle sans souris).
    public func drawSampleStrokes() {
        guard activeTool == .draw, let screen = NSScreen.main else { return }
        let id = screen.displayID
        let o = CGPoint(x: screen.frame.midX - 360, y: screen.frame.midY - 120)
        func add(_ kind: DrawKind, _ color: RGBA, _ pts: [CGPoint], filled: Bool = false, width: Double = 5) {
            drawModel.beginStroke(kind: kind, color: color, width: width, at: pts[0], surface: id, filled: filled)
            pts.dropFirst().forEach { drawModel.extendStroke(to: $0) }
            drawModel.endStroke()
        }
        add(.pen, .red, (0...40).map { CGPoint(x: o.x + Double($0) * 6, y: o.y + 120 + sin(Double($0) / 4) * 40) })
        add(.highlighter, .yellow, [CGPoint(x: o.x, y: o.y + 40), CGPoint(x: o.x + 240, y: o.y + 40)], width: 8)
        add(.arrow, .blue, [CGPoint(x: o.x + 300, y: o.y), CGPoint(x: o.x + 460, y: o.y + 90)])
        add(.rectangle, .green, [CGPoint(x: o.x + 480, y: o.y), CGPoint(x: o.x + 620, y: o.y + 100)], filled: true)
        add(.ellipse, .purple, [CGPoint(x: o.x + 520, y: o.y + 140), CGPoint(x: o.x + 680, y: o.y + 230)])
        add(.line, .white, [CGPoint(x: o.x, y: o.y), CGPoint(x: o.x + 200, y: o.y - 30)])
        drawModel.addText("Texte", at: CGPoint(x: o.x + 280, y: o.y + 150), color: .red, fontSize: 40, surface: id)
    }

    /// État des fenêtres, pour les vérifications manuelles.
    public func describe() -> String {
        "outil actif: \(activeTool?.rawValue ?? "aucun")\n" + overlays.describe() + "\n" + toolbar.describe()
    }
}

/// Relais cible/action du NSColorPanel partagé, placé au-dessus des overlays.
@MainActor
final class ColorPanelBridge: NSObject {
    private var onChange: ((RGBA) -> Void)?

    func present(initial: RGBA, onChange: @escaping (RGBA) -> Void) {
        self.onChange = nil
        let panel = NSColorPanel.shared
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = initial.nsColor
        panel.setTarget(self)
        panel.setAction(#selector(changed(_:)))
        self.onChange = onChange
        panel.orderFrontRegardless()
    }

    @objc private func changed(_ sender: NSColorPanel) {
        guard let c = sender.color.usingColorSpace(.sRGB) else { return }
        onChange?(RGBA(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent)))
    }
}
