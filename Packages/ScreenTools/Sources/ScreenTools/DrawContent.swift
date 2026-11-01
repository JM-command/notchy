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

        func fillShape(_ path: CGPath) {
            guard stroke.filled else { return }
            ctx.setFillColor(stroke.color.nsColor.withAlphaComponent(stroke.color.a * Stroke.fillAlpha).cgColor)
            ctx.addPath(path); ctx.fillPath()
        }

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
            if let r = stroke.rect {
                fillShape(CGPath(rect: r, transform: nil))
                ctx.stroke(r)
            }
        case .ellipse:
            if let r = stroke.rect {
                fillShape(CGPath(ellipseIn: r, transform: nil))
                ctx.strokeEllipse(in: r)
            }
        case .line:
            guard let end = stroke.end else { return }
            ctx.move(to: first); ctx.addLine(to: end); ctx.strokePath()
        case .arrow:
            guard let end = stroke.end else { return }
            ctx.move(to: first); ctx.addLine(to: end); ctx.strokePath()
            if let (a, b) = stroke.arrowHead {
                ctx.move(to: a); ctx.addLine(to: end); ctx.addLine(to: b); ctx.strokePath()
            }
        case .text:
            guard let rect = stroke.textRect else { return }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: stroke.fontSize, weight: .semibold),
                .foregroundColor: stroke.color.nsColor,
            ]
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            (stroke.text as NSString).draw(at: rect.origin, withAttributes: attrs)
            NSGraphicsContext.restoreGraphicsState()
        case .eraser:
            break
        }
    }
}

/// Surface de dessin d'un écran. Le modèle vit dans le contrôleur (undo global entre écrans).
@MainActor
final class DrawContent: NSView, OverlayContent, NSTextFieldDelegate {
    private weak var controller: ScreenToolsController?
    private let screen: NSScreen
    private var editor: NSTextField?
    private var editorOrigin: CGPoint = .zero

    init(screen: NSScreen, controller: ScreenToolsController) {
        self.screen = screen; self.controller = controller
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: controller?.settings.draw.kind == .text ? .iBeam : .crosshair)
    }

    func begin() {}
    func end() { editor?.removeFromSuperview(); editor = nil }
    func cursorMoved(_ local: CGPoint?) {}
    func settingsChanged() {
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let c = controller else { return }
        ctx.setBlendMode(.copy)
        if c.whiteboard {
            ctx.setFillColor(c.settings.draw.whiteboardColor.nsColor.cgColor)
        } else {
            // Quasi invisible, mais nécessaire pour que la fenêtre reçoive les clics sur les zones vides.
            ctx.setFillColor(NSColor(white: 0, alpha: 0.01).cgColor)
        }
        ctx.fill(dirtyRect)
        ctx.setBlendMode(.normal)
        let id = screen.displayID
        for s in c.drawModel.strokes where s.surface == id { StrokeRenderer.draw(s, in: ctx) }
        if let cur = c.drawModel.current, cur.surface == id { StrokeRenderer.draw(cur, in: ctx) }
    }

    // MARK: - Souris

    private func local(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        guard let c = controller else { return }
        commitText()
        window?.makeFirstResponder(self)
        let p = local(event)
        switch c.settings.draw.kind {
        case .text: beginText(at: p)
        case .eraser: c.erase(at: p, surface: screen.displayID)
        default: c.beginStroke(at: p, surface: screen.displayID, filled: event.modifierFlags.contains(.option))
        }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let c = controller else { return }
        let p = local(event)
        if c.settings.draw.kind == .eraser { c.erase(at: p, surface: screen.displayID) }
        else { c.extendStroke(to: p, constrain: event.modifierFlags.contains(.shift)) }
    }
    override func mouseUp(with event: NSEvent) { controller?.endStroke() }

    // MARK: - Texte

    private func beginText(at p: CGPoint) {
        guard let c = controller else { return }
        let size = c.settings.draw.fontSize
        let field = NSTextField(frame: NSRect(x: p.x, y: p.y, width: 320, height: size * 1.4))
        field.font = .systemFont(ofSize: size, weight: .semibold)
        field.textColor = c.settings.draw.color.nsColor
        field.drawsBackground = false
        field.isBordered = false
        field.focusRingType = .none
        field.placeholderString = "Texte"
        field.delegate = self
        addSubview(field)
        editor = field
        editorOrigin = p
        window?.makeFirstResponder(field)
    }

    private func commitText() {
        guard let f = editor, let c = controller else { return }
        editor = nil
        let text = f.stringValue
        f.removeFromSuperview()
        c.addText(text, at: editorOrigin, surface: screen.displayID)
    }

    private func cancelText() {
        editor?.removeFromSuperview(); editor = nil
        window?.makeFirstResponder(self)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertNewline(_:)) { commitText(); window?.makeFirstResponder(self); return true }
        if selector == #selector(NSResponder.cancelOperation(_:)) { cancelText(); return true }
        return false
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
        case 48: c.toggleToolbar(); return         // Tab
        default: break
        }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let ctrlOpt = event.modifierFlags.contains([.control, .option])
        if ctrlOpt, let n = Int(key), n >= 1, n <= 9 {      // Ctrl+Option+1..9 règle l'épaisseur
            c.setDrawLineWidth(Double(n) * 5); return
        }
        switch key {
        case "f", "p": c.setDrawKind(.pen)
        case "h": c.setDrawKind(.highlighter)
        case "a": c.setDrawKind(.arrow)
        case "l": c.setDrawKind(.line)
        case "r": c.setDrawKind(.rectangle)
        case "t": c.setDrawKind(.text)
        case "e": c.setDrawKind(.eraser)
        case "w": c.toggleWhiteboard()
        case "c": c.setDrawKind(.ellipse)
        case "u": c.undoDrawing()
        case "[", "è": c.stepDrawWidth(-1)
        case "]", "\"": c.stepDrawWidth(1)
        case "6": c.randomizeDrawColor()
        case let k where "12345".contains(k) && !k.isEmpty:
            if let i = Int(k) { c.pickFavorite(i - 1) }
        default: super.keyDown(with: event)
        }
    }
}
