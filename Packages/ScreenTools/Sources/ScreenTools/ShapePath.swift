import AppKit
import ScreenToolsCore

enum ShapePath {
    /// Contour d'une forme dans `rect` (rectangle déjà au bon rapport, voir `ShapeKind.aspect`).
    static func path(_ shape: ShapeKind, in rect: CGRect) -> CGPath {
        switch shape {
        case .circle:
            return CGPath(ellipseIn: rect, transform: nil)
        case .rectangle:
            return CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        case .squircle:
            let r = min(rect.width, rect.height) * 0.3
            return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        case .rhombus:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            p.closeSubpath()
            return p
        }
    }

    /// Cadre de la forme de rayon `radius` centrée en `c`.
    static func frame(_ shape: ShapeKind, center c: CGPoint, radius: Double) -> CGRect {
        let h = radius * shape.aspect
        return CGRect(x: c.x - radius, y: c.y - h, width: 2 * radius, height: 2 * h)
    }
}
