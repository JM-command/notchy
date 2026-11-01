import AppKit
import ScreenToolsCore

public enum ScreenTool: String, CaseIterable, Sendable {
    case spotlight, zoom, draw
}

/// API unique des outils d'écran : activer, désactiver, basculer, régler, dessiner.
/// Un seul outil actif à la fois ; passer d'un outil à l'autre remplace le contenu des fenêtres existantes.
@MainActor
public final class ScreenToolsController {
    public var settings: ScreenToolsSettings {
        didSet {
            settings = settings.clamped()
            overlays.settingsChanged()
            if hotkeysInstalled && settings.hotkeys != oldValue.hotkeys { installHotkeys() }
        }
    }

    public private(set) var activeTool: ScreenTool?
    public var onActiveToolChange: ((ScreenTool?) -> Void)?
    public var onError: ((String) -> Void)?

    /// Traits du mode dessin. Effacé quand on quitte le dessin.
    public internal(set) var drawModel = DrawingModel() {
        didSet { overlays.surfaces.forEach { ($0.content as? DrawContent)?.needsDisplay = true } }
    }

    private let overlays = OverlayManager()
    private let hotkeys = Hotkeys()
    private var hotkeysInstalled = false
    private static let escapeID = "draw-escape"

    public init(settings: ScreenToolsSettings = ScreenToolsSettings()) {
        self.settings = settings.clamped()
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
        case .draw:
            overlays.show(interactive: true) { [weak self] screen in
                DrawContent(screen: screen, controller: self!)
            }
            // Filet de sécurité si la fenêtre ne reçoit pas le clavier : Échap global tant qu'on dessine.
            hotkeys.set(Self.escapeID, Shortcut(keyCode: 53, modifiers: 0)) { [weak self] in self?.deactivate() }
        }
        onActiveToolChange?(tool)
    }

    public func deactivate() {
        guard activeTool != nil else { return }
        if activeTool == .draw { leaveDrawing() }
        activeTool = nil
        overlays.hide()
        onActiveToolChange?(nil)
    }

    private func leaveDrawing() {
        hotkeys.remove(Self.escapeID)
        drawModel = DrawingModel()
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
        case .deactivate: deactivate()
        }
    }

    // MARK: - Dessin

    public func setDrawKind(_ kind: DrawKind) { settings.draw.kind = kind }
    public func setDrawColor(_ color: RGBA) { settings.draw.color = color }
    public func setDrawLineWidth(_ width: Double) { settings.draw.lineWidth = width }

    /// Passe à l'épaisseur prédéfinie suivante (+1) ou précédente (-1).
    public func stepDrawWidth(_ delta: Int) {
        let presets = DrawSettings.widthPresets
        let current = presets.enumerated().min { abs($0.element - settings.draw.lineWidth) < abs($1.element - settings.draw.lineWidth) }?.offset ?? 1
        settings.draw.lineWidth = presets[min(max(current + delta, 0), presets.count - 1)]
    }

    public func undoDrawing() { drawModel.undo() }
    public func redoDrawing() { drawModel.redo() }
    public func clearDrawing() { drawModel.clear() }

    func beginStroke(at p: CGPoint, surface: UInt32) {
        let d = settings.draw
        drawModel.beginStroke(kind: d.kind, color: d.color, width: d.lineWidth, at: p, surface: surface)
    }
    func extendStroke(to p: CGPoint) { drawModel.extendStroke(to: p) }
    func endStroke() { drawModel.endStroke() }

    /// État des fenêtres, pour les vérifications manuelles.
    public func describe() -> String {
        "outil actif: \(activeTool?.rawValue ?? "aucun")\n" + overlays.describe()
    }
}
