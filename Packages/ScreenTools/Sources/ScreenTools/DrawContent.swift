import AppKit
import ScreenToolsCore

enum StrokeRenderer {
    static func draw(_ stroke: Stroke, in ctx: CGContext) {
        guard let first = stroke.points.first else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let color = stroke.color.nsColor.withAlphaComponent(stroke.drawnAlpha).cgColor
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(stroke.drawnWidth)
        ctx.setLineCap(stroke.kind == .highlighter ? .butt : .round)
        ctx.setLineJoin(.round)

        switch stroke.kind {
        case .pen, .highlighter:
            if stroke.points.count == 1 {
                let r = stroke.drawnWidth / 2
                ctx.fillEllipse(in: CGRect(x: first.x - r, y: first.y - r, width: 2 * r, height: 2 * r))
            } else {
                ctx.addLines(between: stroke.points)
                ctx.strokePath()
            }
        case .rectangle:
            if let r = stroke.rect { ctx.stroke(r) }
        case .arrow:
            guard let end = stroke.end else { return }
            ctx.move(to: first); ctx.addLine(to: end); ctx.strokePath()
            if let (a, b) = stroke.arrowHead {
                ctx.move(to: a); ctx.addLine(to: end); ctx.addLine(to: b); ctx.strokePath()
            }
        }
    }
}

/// Surface de dessin d'un écran. Le modèle vit dans le contrôleur (undo global entre écrans).
@MainActor
final class DrawContent: NSView, OverlayContent {
    private weak var controller: ScreenToolsController?
    private let screen: NSScreen

    init(screen: NSScreen, controller: ScreenToolsController) {
        self.screen = screen; self.controller = controller
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    func begin() {}
    func end() {}
    func cursorMoved(_ local: CGPoint?) {}
    func settingsChanged() { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let model = controller?.drawModel else { return }
        // Quasi invisible, mais nécessaire pour que la fenêtre reçoive les clics sur les zones vides.
        ctx.setBlendMode(.copy)
        ctx.setFillColor(NSColor(white: 0, alpha: 0.01).cgColor)
        ctx.fill(dirtyRect)
        ctx.setBlendMode(.normal)
        let id = screen.displayID
        for s in model.strokes where s.surface == id { StrokeRenderer.draw(s, in: ctx) }
        if let c = model.current, c.surface == id { StrokeRenderer.draw(c, in: ctx) }
    }

    // MARK: - Souris

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        controller?.beginStroke(at: convert(event.locationInWindow, from: nil), surface: screen.displayID)
    }
    override func mouseDragged(with event: NSEvent) {
        controller?.extendStroke(to: convert(event.locationInWindow, from: nil))
    }
    override func mouseUp(with event: NSEvent) {
        controller?.endStroke()
    }

    // MARK: - Clavier

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "z" else { return false }
        if event.modifierFlags.contains(.shift) { controller?.redoDrawing() } else { controller?.undoDrawing() }
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard let c = controller else { return }
        switch event.keyCode {
        case 53: c.deactivate(); return            // Échap
        case 51, 117: c.clearDrawing(); return     // Suppr
        default: break
        }
        switch event.charactersIgnoringModifiers?.lowercased() ?? "" {
        case "p": c.setDrawKind(.pen)
        case "h": c.setDrawKind(.highlighter)
        case "a": c.setDrawKind(.arrow)
        case "r": c.setDrawKind(.rectangle)
        case "c": c.clearDrawing()
        case "u": c.undoDrawing()
        case "[": c.stepDrawWidth(-1)
        case "]": c.stepDrawWidth(1)
        case let k where "123456".contains(k) && !k.isEmpty:
            if let i = Int(k), i >= 1, i <= RGBA.palette.count { c.setDrawColor(RGBA.palette[i - 1]) }
        default: super.keyDown(with: event)
        }
    }
}
