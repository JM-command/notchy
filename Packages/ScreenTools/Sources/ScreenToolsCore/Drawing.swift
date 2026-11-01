import Foundation
import CoreGraphics

public struct RGBA: Codable, Equatable, Hashable, Sendable {
    public var r: Double, g: Double, b: Double, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    public static let red = RGBA(0.95, 0.20, 0.20)
    public static let yellow = RGBA(1.0, 0.82, 0.10)
    public static let green = RGBA(0.20, 0.78, 0.35)
    public static let blue = RGBA(0.20, 0.50, 0.98)
    public static let white = RGBA(1, 1, 1)
    public static let black = RGBA(0, 0, 0)
    /// Palette proposée par la touche 1 à 6 en mode dessin.
    public static let palette: [RGBA] = [.red, .yellow, .green, .blue, .white, .black]
}

public enum DrawKind: String, Codable, CaseIterable, Sendable {
    case pen, highlighter, arrow, rectangle
}

public struct Stroke: Equatable, Identifiable, Sendable {
    public static let highlighterWidthFactor = 4.0
    public static let highlighterAlpha = 0.35
    /// Distance minimale (en points) pour qu'une flèche ou un rectangle compte.
    public static let minShapeLength = 3.0

    public let id: UUID
    public var kind: DrawKind
    public var color: RGBA
    /// Épaisseur de base choisie par l'utilisateur.
    public var width: Double
    /// Points dans le repère de l'écran (origine en bas à gauche). Pour les formes : début puis fin.
    public var points: [CGPoint]
    /// Identifiant de l'écran où le trait a été tracé.
    public var surface: UInt32

    public init(id: UUID = UUID(), kind: DrawKind, color: RGBA, width: Double, points: [CGPoint], surface: UInt32 = 0) {
        self.id = id; self.kind = kind; self.color = color; self.width = width
        self.points = points; self.surface = surface
    }

    public var drawnWidth: Double { kind == .highlighter ? width * Self.highlighterWidthFactor : width }
    public var drawnAlpha: Double { kind == .highlighter ? Self.highlighterAlpha : color.a }
    public var isShape: Bool { kind == .arrow || kind == .rectangle }
    public var start: CGPoint? { points.first }
    public var end: CGPoint? { points.last }

    public var length: Double {
        guard let s = start, let e = end else { return 0 }
        return hypot(Double(e.x - s.x), Double(e.y - s.y))
    }

    /// Une forme trop petite est ignorée ; un trait à main levée d'un seul point reste un point.
    public var isDegenerate: Bool {
        if points.isEmpty { return true }
        return isShape && length < Self.minShapeLength
    }

    /// Rectangle normalisé (largeur et hauteur positives) entre début et fin.
    public var rect: CGRect? {
        guard let s = start, let e = end else { return nil }
        return CGRect(x: min(s.x, e.x), y: min(s.y, e.y), width: abs(e.x - s.x), height: abs(e.y - s.y))
    }

    /// Les deux extrémités de la pointe de flèche (à tracer depuis `end`).
    public var arrowHead: (CGPoint, CGPoint)? {
        guard kind == .arrow, let s = start, let e = end, length >= Self.minShapeLength else { return nil }
        return Stroke.arrowHead(from: s, to: e, width: width)
    }

    public static func arrowHead(from: CGPoint, to: CGPoint, width: Double) -> (CGPoint, CGPoint) {
        let theta = atan2(Double(to.y - from.y), Double(to.x - from.x))
        let len = max(12.0, width * 4.0)
        let spread = 28.0 * .pi / 180.0
        func tip(_ a: Double) -> CGPoint {
            CGPoint(x: Double(to.x) - len * cos(a), y: Double(to.y) - len * sin(a))
        }
        return (tip(theta - spread), tip(theta + spread))
    }
}

/// Modèle de dessin : traits validés, trait en cours, historique undo/redo.
/// Effacer tout est un événement d'historique, donc annulable.
public struct DrawingModel: Equatable, Sendable {
    /// Écart minimal entre deux points d'un trait à main levée.
    public static let minPointDistance = 0.75

    private enum Action: Equatable, Sendable {
        case added(Stroke)
        case cleared([Stroke])
    }

    public private(set) var strokes: [Stroke] = []
    public private(set) var current: Stroke?
    private var undoStack: [Action] = []
    private var redoStack: [Action] = []

    public init() {}

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var isEmpty: Bool { strokes.isEmpty && current == nil }

    public mutating func beginStroke(kind: DrawKind, color: RGBA, width: Double, at p: CGPoint, surface: UInt32 = 0) {
        current = Stroke(kind: kind, color: color, width: width, points: [p], surface: surface)
    }

    public mutating func extendStroke(to p: CGPoint) {
        guard var s = current else { return }
        if s.isShape {
            s.points = [s.points[0], p]
        } else if let last = s.points.last,
                  hypot(Double(p.x - last.x), Double(p.y - last.y)) >= Self.minPointDistance {
            s.points.append(p)
        }
        current = s
    }

    /// Valide le trait en cours. Retourne false s'il est ignoré (forme trop petite).
    @discardableResult
    public mutating func endStroke() -> Bool {
        guard let s = current else { return false }
        current = nil
        guard !s.isDegenerate else { return false }
        strokes.append(s)
        undoStack.append(.added(s))
        redoStack.removeAll()
        return true
    }

    public mutating func cancelStroke() { current = nil }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let action = undoStack.popLast() else { return false }
        switch action {
        case .added(let s): strokes.removeAll { $0.id == s.id }
        case .cleared(let old): strokes = old
        }
        redoStack.append(action)
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let action = redoStack.popLast() else { return false }
        switch action {
        case .added(let s): strokes.append(s)
        case .cleared: strokes = []
        }
        undoStack.append(action)
        return true
    }

    /// Efface tout (annulable). Sans effet s'il n'y a rien à effacer.
    @discardableResult
    public mutating func clear() -> Bool {
        guard !strokes.isEmpty else { return false }
        undoStack.append(.cleared(strokes))
        redoStack.removeAll()
        strokes = []
        current = nil
        return true
    }
}
