#!/usr/bin/env swift
// Génère le fond de la fenêtre du DMG (660x400 pt, rendu @2x).
// Usage : swift Scripts/make-dmg-background.swift out.png
import AppKit

let W: CGFloat = 660, H: CGFloat = 400, scale: CGFloat = 2
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, a])! }

// Fond sombre dans l'esprit de la notch, halo violet et menthe. Les libellés du Finder restent noirs : on pose une pastille claire dessous.
let bg = CGGradient(colorsSpace: cs, colors: [c(0x14142B), c(0x07070F)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])
let glow = CGGradient(colorsSpace: cs, colors: [c(0x7B5CFF, 0.35), c(0x7B5CFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: W / 2, y: H * 0.55), startRadius: 0, endCenter: CGPoint(x: W / 2, y: H * 0.55), endRadius: 320, options: [])
let mint = CGGradient(colorsSpace: cs, colors: [c(0x5CFFC4, 0.14), c(0x5CFFC4, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(mint, startCenter: CGPoint(x: 560, y: 40), startRadius: 0, endCenter: CGPoint(x: 560, y: 40), endRadius: 260, options: [])

// Pastilles claires sous les libellés (app x=170, Applications x=490, libellé vers y=266 en haut-gauche)
for x in [170.0, 490.0] {
    let r = CGRect(x: x - 62, y: H - 266 - 13, width: 124, height: 26)
    ctx.setFillColor(c(0xF2F2FA, 0.96))
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: 13, cornerHeight: 13, transform: nil)); ctx.fillPath()
}

// Flèche lumineuse entre l'app et Applications, centrée sur y=190 (haut-gauche)
let y: CGFloat = H - 190
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 14, color: c(0x5CFFC4, 0.9))
ctx.setStrokeColor(c(0x5CFFC4, 0.95)); ctx.setLineWidth(5); ctx.setLineCap(.round); ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: 255, y: y)); ctx.addLine(to: CGPoint(x: 405, y: y)); ctx.strokePath()
ctx.move(to: CGPoint(x: 385, y: y + 18)); ctx.addLine(to: CGPoint(x: 408, y: y)); ctx.addLine(to: CGPoint(x: 385, y: y - 18)); ctx.strokePath()
ctx.restoreGState()

func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
    let p = NSMutableParagraphStyle(); p.alignment = .center
    let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p]
    NSAttributedString(string: s, attributes: a).draw(in: NSRect(x: 0, y: y, width: W, height: size + 8))
}
text("Notchy", size: 24, weight: .semibold, color: NSColor.white, y: H - 60)
text("Glisse l'app dans Applications pour l'installer", size: 13, weight: .regular, color: NSColor(white: 1, alpha: 0.6), y: 34)

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
