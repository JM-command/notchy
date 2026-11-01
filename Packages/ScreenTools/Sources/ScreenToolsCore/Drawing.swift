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
    public static let purple = RGBA(0.62, 0.32, 0.92)
    public static let navy = RGBA(0.07, 0.10, 0.22)
    public static let white = RGBA(1, 1, 1)
    public static let black = RGBA(0, 0, 0)
    /// Palette proposée par la touche 1 à 6 en mode dessin.
    public static let palette: [RGBA] = [.red, .yellow, .green, .blue, .white, .black]
    /// Couleurs favorites par défaut de la barre d'outils (touches 1 à 5).
    public static let defaultFavorites: [RGBA] = [RGBA(0.30, 0.72, 1.0), RGBA(0.94, 0.25, 0.35), RGBA(0.42, 1.0, 0.31), RGBA(1.0, 1.0, 0.25), RGBA(0.48, 0.31, 0.78)]

    public func withAlpha(_ alpha: Double) -> RGBA { RGBA(r, g, b, alpha) }

    /// Couleur depuis teinte, saturation, luminosité (toutes dans 0...1).
    public static func hsb(_ h: Double, _ s: Double, _ v: Double) -> RGBA {
        let hh = (h - h.rounded(.down)) * 6
        let i = Int(hh) % 6, f = hh - Double(Int(hh))
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        switch i {
        case 0: return RGBA(v, t, p)
        case 1: return RGBA(q, v, p)
        case 2: return RGBA(p, v, t)
        case 3: return RGBA(p, q, v)
        case 4: return RGBA(t, p, v)
        default: return RGBA(v, p, q)
        }
    }

    /// Couleur vive aléatoire (saturation et luminosité hautes, lisible sur tout fond).
    public static func random<G: RandomNumberGenerator>(using g: inout G) -> RGBA {
        hsb(Double.random(in: 0..<1, using: &g), Double.random(in: 0.65...1, using: &g), Double.random(in: 0.8...1, using: &g))
    }
}

/// Formes du curseur, du projecteur et de la loupe.
public enum ShapeKind: String, Codable, CaseIterable, Sendable {
    case circle, rectangle, rhombus, squircle
    /// Rapport hauteur / largeur du cadre de la forme.
    public var aspect: Double { self == .rectangle ? 0.7 : 1 }
}

public enum DrawKind: String, Codable, CaseIterable, Sendable {
    case pen, highlighter, arrow, line, rectangle, ellipse, text, eraser

    /// Forme définie par un point de départ et un point d'arrivée.
    public var isShape: Bool { self == .arrow || self == .line || self == .rectangle || self == .ellipse }
}

public enum ShapeGeometry {
    /// Contraint la fin d'une forme (touche Maj) : angle au pas de 45° pour ligne et flèche,
    /// carré ou cercle parfait pour rectangle et ellipse.
    public static func constrain(_ kind: DrawKind, from a: CGPoint, to b: CGPoint) -> CGPoint {
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        switch kind {
        case .line, .arrow:
            let len = hypot(dx, dy)
            guard len > 0 else { return b }
            let step = Double.pi / 4
            let ang = (atan2(dy, dx) / step).rounded() * step
            return CGPoint(x: Double(a.x) + len * cos(ang), y: Double(a.y) + len * sin(ang))
        case .rectangle, .ellipse:
            let side = max(abs(dx), abs(dy))
            return CGPoint(x: Double(a.x) + (dx < 0 ? -side : side), y: Double(a.y) + (dy < 0 ? -side : side))
        default:
            return b
        }
    }

    /// Distance d'un point à un segment.
    public static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> Double {
        let abx = Double(b.x - a.x), aby = Double(b.y - a.y)
        let l2 = abx * abx + aby * aby
        let t = l2 == 0 ? 0 : min(max((Double(p.x - a.x) * abx + Double(p.y - a.y) * aby) / l2, 0), 1)
        return hypot(Double(p.x) - (Double(a.x) + t * abx), Double(p.y) - (Double(a.y) + t * aby))
    }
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
    /// Rectangle et ellipse remplis d'une teinte semi-transparente.
    public var filled: Bool
    /// Contenu et corps du texte (outil texte).
    public var text: String
    public var fontSize: Double

    public static let fillAlpha = 0.3

    public init(id: UUID = UUID(), kind: DrawKind, color: RGBA, width: Double, points: [CGPoint], surface: UInt32 = 0,
                filled: Bool = false, text: String = "", fontSize: Double = 40) {
        self.id = id; self.kind = kind; self.color = color; self.width = width
        self.points = points; self.surface = surface
        self.filled = filled; self.text = text; self.fontSize = fontSize
    }

    public var drawnWidth: Double { kind == .highlighter ? width * Self.highlighterWidthFactor : width }
    public var drawnAlpha: Double { kind == .highlighter ? Self.highlighterAlpha : color.a }
    public var isShape: Bool { kind.isShape }
    public var start: CGPoint? { points.first }
    public var end: CGPoint? { points.last }

    public var length: Double {
        guard let s = start, let e = end else { return 0 }
        return hypot(Double(e.x - s.x), Double(e.y - s.y))
    }

    /// Une forme trop petite est ignorée ; un trait à main levée d'un seul point reste un point.
    public var isDegenerate: Bool {
        if points.isEmpty { return true }
        if kind == .text { return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return isShape && length < Self.minShapeLength
    }

    /// Cadre estimé du texte (origine en bas à gauche, au point de départ).
    public var textRect: CGRect? {
        guard kind == .text, let s = start else { return nil }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let longest = lines.map(\.count).max() ?? 0
        return CGRect(x: s.x, y: s.y, width: max(Double(longest), 1) * fontSize * 0.6, height: Double(lines.count) * fontSize * 1.25)
    }

    /// Le point `p` touche-t-il ce trait (gomme) ? `tolerance` en points.
    public func hits(_ p: CGPoint, tolerance: Double) -> Bool {
        let reach = tolerance + drawnWidth / 2
        switch kind {
        case .pen, .highlighter:
            if points.count == 1 { return hypot(Double(p.x - points[0].x), Double(p.y - points[0].y)) <= reach }
            for i in 1..<points.count where ShapeGeometry.distance(from: p, toSegment: points[i - 1], points[i]) <= reach { return true }
            return false
        case .line, .arrow:
            guard let s = start, let e = end else { return false }
            return ShapeGeometry.distance(from: p, toSegment: s, e) <= reach
        case .rectangle:
            guard let r = rect else { return false }
            if filled, r.insetBy(dx: -reach, dy: -reach).contains(p) { return true }
            let c = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
            return (0..<4).contains { ShapeGeometry.distance(from: p, toSegment: c[$0], c[($0 + 1) % 4]) <= reach }
        case .ellipse:
            guard let r = rect, r.width > 0, r.height > 0 else { return false }
            let nx = Double(p.x - r.midX) / (r.width / 2), ny = Double(p.y - r.midY) / (r.height / 2)
            let d = hypot(nx, ny)
            if filled { return d <= 1 + reach / (min(r.width, r.height) / 2) }
            // Distance au bord approchée dans le repère normalisé, ramenée en points.
            return abs(d - 1) * (min(r.width, r.height) / 2) <= reach
        case .text:
            return textRect?.insetBy(dx: -tolerance, dy: -tolerance).contains(p) ?? false
        case .eraser:
            return false
        }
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
        case removed(Stroke, index: Int)
    }

    public private(set) var strokes: [Stroke] = []
    public private(set) var current: Stroke?
    private var undoStack: [Action] = []
    private var redoStack: [Action] = []

    public init() {}

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var isEmpty: Bool { strokes.isEmpty && current == nil }

    public mutating func beginStroke(kind: DrawKind, color: RGBA, width: Double, at p: CGPoint, surface: UInt32 = 0, filled: Bool = false) {
        guard kind != .text, kind != .eraser else { return }
        current = Stroke(kind: kind, color: color, width: width, points: [p], surface: surface, filled: filled)
    }

    /// Ajoute un texte (annulable). Ignoré s'il est vide.
    @discardableResult
    public mutating func addText(_ text: String, at p: CGPoint, color: RGBA, fontSize: Double, surface: UInt32 = 0) -> Bool {
        let s = Stroke(kind: .text, color: color, width: 1, points: [p], surface: surface, text: text, fontSize: fontSize)
        guard !s.isDegenerate else { return false }
        strokes.append(s)
        undoStack.append(.added(s))
        redoStack.removeAll()
        return true
    }

    /// Gomme : retire le trait le plus récent touché en `p` (annulable).
    @discardableResult
    public mutating func erase(at p: CGPoint, tolerance: Double = 6, surface: UInt32 = 0) -> Bool {
        guard let i = strokes.lastIndex(where: { $0.surface == surface && $0.hits(p, tolerance: tolerance) }) else { return false }
        let s = strokes.remove(at: i)
        undoStack.append(.removed(s, index: i))
        redoStack.removeAll()
        return true
    }

    /// `constrain` : applique la contrainte Maj (45°, carré, cercle) à la forme en cours.
    public mutating func extendStroke(to point: CGPoint, constrain: Bool = false) {
        guard var s = current else { return }
        var p = point
        if constrain, s.isShape { p = ShapeGeometry.constrain(s.kind, from: s.points[0], to: point) }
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
        case .removed(let s, let i): strokes.insert(s, at: min(i, strokes.count))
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
        case .removed(let s, _): strokes.removeAll { $0.id == s.id }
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
