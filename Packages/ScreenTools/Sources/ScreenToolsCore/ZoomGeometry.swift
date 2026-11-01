import Foundation
import CoreGraphics

public struct ZoomLayout: Equatable, Sendable {
    /// Cadre de la loupe, dans le repère de l'écran (origine en bas à gauche).
    public var lensFrame: CGRect
    /// Zone de l'écran affichée dans la loupe (même repère), toujours contenue dans l'écran.
    public var sourceRect: CGRect
    /// Cadre de l'image de l'écran entier, agrandie, dans le repère de la loupe.
    public var contentFrame: CGRect
}

public enum ZoomGeometry {
    public static let minFactor = 1.25
    public static let maxFactor = 8.0

    public static func clampFactor(_ f: Double) -> Double { min(max(f, minFactor), maxFactor) }

    /// Calcule la loupe carrée pour un curseur donné.
    /// - cursor : position dans le repère de l'écran, origine en bas à gauche (hors écran : ramenée dedans).
    /// - lensSize : côté voulu de la loupe en points (réduit si l'écran est plus petit).
    public static func layout(cursor: CGPoint, screenSize: CGSize, lensSize: Double, factor: Double) -> ZoomLayout {
        let f = clampFactor(factor)
        let w = Double(screenSize.width), h = Double(screenSize.height)
        let side = max(1.0, min(lensSize, min(w, h)))
        let cx = min(max(Double(cursor.x), 0), w)
        let cy = min(max(Double(cursor.y), 0), h)

        let lensX = min(max(cx - side / 2, 0), w - side)
        let lensY = min(max(cy - side / 2, 0), h - side)

        let srcSide = side / f
        let srcX = min(max(cx - srcSide / 2, 0), w - srcSide)
        let srcY = min(max(cy - srcSide / 2, 0), h - srcSide)

        return ZoomLayout(
            lensFrame: CGRect(x: lensX, y: lensY, width: side, height: side),
            sourceRect: CGRect(x: srcX, y: srcY, width: srcSide, height: srcSide),
            contentFrame: CGRect(x: -srcX * f, y: -srcY * f, width: w * f, height: h * f)
        )
    }
}

extension ZoomGeometry {
    /// Facteur après `clicks` crans de molette (positif = plus fort), borné.
    public static func steppedFactor(_ factor: Double, clicks: Int, step: Double) -> Double {
        clampFactor(factor + Double(clicks) * step)
    }
}
