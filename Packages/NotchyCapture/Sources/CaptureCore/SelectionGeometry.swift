import CoreGraphics

/// Géométrie de la sélection. Les points sont en coordonnées vue d'un écran (origine en bas à gauche, AppKit).
public enum SelectionGeometry {
    public static let minimumSide: CGFloat = 4

    /// Rectangle entre deux points, quel que soit le sens du glisser, borné à l'écran.
    public static func rect(from a: CGPoint, to b: CGPoint, within bounds: CGSize) -> CGRect {
        let x0 = clamp(min(a.x, b.x), 0, bounds.width), x1 = clamp(max(a.x, b.x), 0, bounds.width)
        let y0 = clamp(min(a.y, b.y), 0, bounds.height), y1 = clamp(max(a.y, b.y), 0, bounds.height)
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    public static func isUsable(_ rect: CGRect) -> Bool {
        rect.width >= minimumSide && rect.height >= minimumSide
    }

    /// Rectangle en coordonnées d'affichage ScreenCaptureKit (origine en haut à gauche, en points).
    public static func displayRect(fromViewRect rect: CGRect, screenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: screenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Taille de l'image en pixels pour un rectangle en points. Au moins 1 pixel par côté.
    public static func pixelSize(for rect: CGRect, scale: CGFloat) -> (width: Int, height: Int) {
        (max(1, Int((rect.width * scale).rounded())), max(1, Int((rect.height * scale).rounded())))
    }

    private static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(max(v, lo), hi) }
}
