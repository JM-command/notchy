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

// Fond clair sobre (les libellés du Finder sont noirs), très léger dégradé lavande
let bg = CGGradient(colorsSpace: cs, colors: [c(0xF7F7FD), c(0xE3E4F6)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])
let glow = CGGradient(colorsSpace: cs, colors: [c(0x7B5CFF, 0.10), c(0x7B5CFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: W / 2, y: H * 0.5), startRadius: 0, endCenter: CGPoint(x: W / 2, y: H * 0.5), endRadius: 300, options: [])

// Flèche entre l'app (x=170) et Applications (x=490), centrée sur y=200 (haut-gauche) donc 200 aussi en bas-gauche
let y: CGFloat = H - 190
ctx.setStrokeColor(c(0x4B49E0, 0.85)); ctx.setLineWidth(5); ctx.setLineCap(.round); ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: 255, y: y)); ctx.addLine(to: CGPoint(x: 405, y: y)); ctx.strokePath()
ctx.move(to: CGPoint(x: 385, y: y + 18)); ctx.addLine(to: CGPoint(x: 408, y: y)); ctx.addLine(to: CGPoint(x: 385, y: y - 18)); ctx.strokePath()

func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
    let p = NSMutableParagraphStyle(); p.alignment = .center
    let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: p]
    NSAttributedString(string: s, attributes: a).draw(in: NSRect(x: 0, y: y, width: W, height: size + 8))
}
text("Notchy", size: 22, weight: .semibold, color: NSColor(red: 0.10, green: 0.10, blue: 0.24, alpha: 1), y: H - 56)
text("Glisse l'app dans Applications pour l'installer", size: 13, weight: .regular, color: NSColor(red: 0.10, green: 0.10, blue: 0.24, alpha: 0.6), y: 34)

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
