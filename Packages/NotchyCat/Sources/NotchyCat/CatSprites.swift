import Foundation
import CoreGraphics

/// Silhouette pleine du chat, dessinée par code (aucun asset externe). Chaque image est une forme
/// unique (union de capsules et d'ellipses) rendue en blanc anti-aliasé sur alpha : en template image,
/// SwiftUI la teinte et elle se fond dans le noir de la notch. Les yeux sont découpés dans la forme.
public enum CatSprites {
    /// Zone de dessin en points ; le chat est rendu à `scale` pixels par point.
    public static let gridWidth = 30
    public static let gridHeight = 17
    public static let runFrameCount = 10
    public static let restFrameCount = 8
    static let scale = 4

    public static let run: [CGImage] = (0..<runFrameCount).map { render(runFrame($0)) }
    public static let rest: [CGImage] = (0..<restFrameCount).map { render(restFrame($0)) }

    // MARK: Rendu

    private static func render(_ draw: (CGContext) -> Void) -> CGImage {
        let w = gridWidth * scale, h = gridHeight * scale
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        ctx.translateBy(x: 1.4, y: 0.4)   // marge : la queue et les pattes ne touchent jamais le bord
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        draw(ctx)
        return ctx.makeImage()!
    }

    private typealias P = CGPoint

    private static func ellipse(_ c: CGContext, _ center: P, _ rx: CGFloat, _ ry: CGFloat, angle: CGFloat = 0) {
        c.saveGState()
        c.translateBy(x: center.x, y: center.y)
        c.rotate(by: angle)
        c.fillEllipse(in: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry))
        c.restoreGState()
    }

    private static func limb(_ c: CGContext, _ pts: [P], width: CGFloat) {
        c.setLineWidth(width)
        c.beginPath()
        c.move(to: pts[0])
        for p in pts.dropFirst() { c.addLine(to: p) }
        c.strokePath()
    }

    /// Queue effilée : chaîne de disques de rayon décroissant le long d'une courbe de Bézier.
    private static func tail(_ c: CGContext, _ p0: P, _ p1: P, _ p2: P, _ p3: P, r0: CGFloat, r1: CGFloat) {
        let n = 28
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n), u = 1 - t
            let x = u*u*u*p0.x + 3*u*u*t*p1.x + 3*u*t*t*p2.x + t*t*t*p3.x
            let y = u*u*u*p0.y + 3*u*u*t*p1.y + 3*u*t*t*p2.y + t*t*t*p3.y
            let r = r0 + (r1 - r0) * t
            c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
    }

    private static func triangle(_ c: CGContext, _ a: P, _ b: P, _ d: P) {
        c.beginPath(); c.move(to: a); c.addLine(to: b); c.addLine(to: d); c.closePath(); c.fillPath()
    }

    /// Tête de profil tournée vers la droite, centrée en `h`. `tilt` incline légèrement l'ensemble.
    private static func head(_ c: CGContext, at h: P, eyeOpen: Bool) {
        ellipse(c, h, 2.7, 2.5)                                           // crâne
        ellipse(c, P(x: h.x + 2.2, y: h.y - 0.7), 1.7, 1.2)               // museau
        triangle(c, P(x: h.x - 2.3, y: h.y + 1.2), P(x: h.x - 1.9, y: h.y + 3.6), P(x: h.x - 0.1, y: h.y + 2.2))
        triangle(c, P(x: h.x - 0.2, y: h.y + 2.1), P(x: h.x + 1.3, y: h.y + 3.5), P(x: h.x + 1.8, y: h.y + 1.2))
        c.saveGState()
        c.setBlendMode(.clear)
        if eyeOpen {
            ellipse(c, P(x: h.x + 1.1, y: h.y + 0.5), 0.55, 0.65)
        } else {
            c.setLineWidth(0.45)
            c.setLineCap(.round)
            c.setStrokeColor(CGColor(gray: 1, alpha: 1))
            c.beginPath()
            c.move(to: P(x: h.x + 0.4, y: h.y + 0.5))
            c.addQuadCurve(to: P(x: h.x + 1.8, y: h.y + 0.5), control: P(x: h.x + 1.1, y: h.y - 0.2))
            c.strokePath()
        }
        c.restoreGState()
    }

    // MARK: Course (galop, tourné vers la droite)

    /// Position du pied sur un cycle : appui (glisse vers l'arrière) puis soulevé (arc vers l'avant).
    private static func foot(_ phase: Double, hip: P, reach: CGFloat, ground: CGFloat, lift: CGFloat) -> P {
        let t = phase - floor(phase)
        let stance = 0.42
        if t < stance {
            let s = CGFloat(t / stance)
            return P(x: hip.x + reach * (1 - 2 * s), y: ground)
        }
        let s = CGFloat((t - stance) / (1 - stance))
        let e = s * s * (3 - 2 * s)
        return P(x: hip.x + reach * (-1 + 2 * e), y: ground + lift * CGFloat(sin(Double.pi * Double(s))))
    }

    /// Deux segments articulés entre `hip` et `foot` ; `bend` = +1 genou vers l'avant, -1 vers l'arrière.
    private static func leg(_ c: CGContext, hip: P, foot: P, bend: CGFloat, width: CGFloat) {
        let a: CGFloat = 3.8, b: CGFloat = 3.8
        var dx = foot.x - hip.x, dy = foot.y - hip.y
        var d = hypot(dx, dy)
        let maxD = a + b - 0.05
        var f = foot
        if d > maxD { dx *= maxD / d; dy *= maxD / d; d = maxD; f = P(x: hip.x + dx, y: hip.y + dy) }
        let along = (a * a - b * b + d * d) / (2 * d)
        let h = sqrt(max(0, a * a - along * along))
        let ux = dx / d, uy = dy / d
        let knee = P(x: hip.x + ux * along + (-uy) * h * bend, y: hip.y + uy * along + ux * h * bend)
        limb(c, [hip, knee, f], width: width)
        ellipse(c, P(x: f.x + 0.5, y: f.y + 0.1), 1.15, 0.8)               // patte
    }

    static func runFrame(_ index: Int) -> (CGContext) -> Void {
        let t = Double(index) / Double(runFrameCount)
        let tau = 2 * Double.pi
        return { c in
            let bob = CGFloat(0.9 * sin(tau * t + 0.6))
            let pitch = CGFloat(0.05 * sin(tau * t + 2.2))
            let ground: CGFloat = 1.0
            let body = P(x: 13.5, y: 8.0 + bob)

            // queue, derrière tout
            let wave = CGFloat(sin(tau * t - 0.8))
            tail(c, P(x: 7.5, y: body.y + 0.6), P(x: 4.5, y: body.y + 1.6 + wave),
                 P(x: 2.8, y: body.y + 2.8 - wave * 1.2), P(x: 0.9, y: body.y + 2.2 + wave * 2.2), r0: 1.0, r1: 0.55)

            // pattes lointaines (légèrement décalées), puis proches
            let hipR = P(x: body.x - 5.4, y: body.y - 1.0), hipF = P(x: body.x + 5.4, y: body.y - 1.0)
            for (hip, ph, bend, reach) in [(hipR, t + 0.56, CGFloat(1), CGFloat(5.6)),
                                           (hipF, t + 0.14, CGFloat(-1), CGFloat(5.0))] {
                leg(c, hip: hip, foot: foot(ph, hip: hip, reach: reach, ground: ground, lift: 2.7), bend: bend, width: 2.0)
            }

            ellipse(c, body, 7.4, 2.8, angle: pitch)                              // corps
            let neckBase = P(x: body.x + 5.4, y: body.y + 0.6)
            let h = P(x: 22.8, y: 10.4 + bob * 0.7)
            limb(c, [neckBase, h], width: 4.4)                                   // cou
            head(c, at: h, eyeOpen: true)

            let hipR2 = P(x: body.x - 4.0, y: body.y - 1.1), hipF2 = P(x: body.x + 4.2, y: body.y - 1.1)
            for (hip, ph, bend, reach) in [(hipR2, t + 0.45, CGFloat(1), CGFloat(5.8)),
                                           (hipF2, t + 0.0, CGFloat(-1), CGFloat(5.8))] {
                leg(c, hip: hip, foot: foot(ph, hip: hip, reach: reach, ground: ground, lift: 2.9), bend: bend, width: 2.3)
            }
        }
    }

    // MARK: Repos (chat en boule, respiration lente)

    static func restFrame(_ index: Int) -> (CGContext) -> Void {
        let t = Double(index) / Double(restFrameCount)
        let breath = CGFloat(sin(2 * Double.pi * t) + 0.3 * sin(6 * Double.pi * t + 1))
        let flick = index == 5 ? CGFloat(0.9) : (index == 6 ? CGFloat(1.4) : (index == 7 ? 0.5 : 0))
        return { c in
            let by: CGFloat = 5.0
            // queue enroulée devant, le long du sol
            tail(c, P(x: 6.2, y: 3.2), P(x: 8.0, y: 0.9), P(x: 16.5, y: 0.9),
                 P(x: 21.0, y: 1.8 + flick), r0: 1.2, r1: 0.6)
            ellipse(c, P(x: 13.5, y: by + 0.3 * breath), 8.4, 3.9 + 0.5 * breath)   // corps, dos qui monte
            ellipse(c, P(x: 9.5, y: by - 0.3), 5.0, 3.4)                             // arrière-train
            head(c, at: P(x: 21.6, y: 5.6 + 0.1 * breath), eyeOpen: false)
            // pattes avant repliées
            ellipse(c, P(x: 22.0, y: 2.1), 2.8, 1.2)
        }
    }
}
