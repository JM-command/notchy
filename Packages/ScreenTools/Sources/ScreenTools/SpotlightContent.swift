import AppKit
import ScreenToolsCore

/// Écran assombri avec un trou adouci autour du curseur. Redessine uniquement les zones touchées.
@MainActor
final class SpotlightContent: NSView, OverlayContent {
    private let settings: () -> SpotlightSettings
    private var center: CGPoint?

    init(settings: @escaping () -> SpotlightSettings) {
        self.settings = settings
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isOpaque: Bool { false }

    func begin() {}
    func end() {}
    func settingsChanged() { needsDisplay = true }

    func cursorMoved(_ local: CGPoint?) {
        let old = center
        center = local
        let r = settings().radius + 4
        func box(_ c: CGPoint) -> NSRect { NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r) }
        switch (old, local) {
        case (nil, nil): break
        case (_?, nil): setNeedsDisplay(bounds)
        case (nil, let n?): setNeedsDisplay(box(n))
        case (let o?, let n?): setNeedsDisplay(box(o).union(box(n)))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let s = settings()
        ctx.saveGState()
        ctx.setBlendMode(.copy)
        ctx.setFillColor(s.color.nsColor.withAlphaComponent(s.opacity).cgColor)
        ctx.fill(dirtyRect)
        if let c = center {
            ctx.setBlendMode(.destinationOut)
            if s.shape == .circle {
                let inner = max(0, s.radius - s.feather) / s.radius
                let colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.black.withAlphaComponent(0).cgColor] as CFArray
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, inner, 1]) {
                    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: s.radius, options: [])
                }
            } else {
                // Bord adouci par couches concentriques, de la plus large à la plus petite.
                let layers = 8
                ctx.setFillColor(NSColor.black.withAlphaComponent(0.4).cgColor)
                for k in 0..<layers {
                    let r = s.radius - s.feather * Double(k) / Double(layers)
                    ctx.addPath(ShapePath.path(s.shape, in: ShapePath.frame(s.shape, center: c, radius: r)))
                    ctx.fillPath()
                }
            }
        }
        ctx.restoreGState()
    }
}
