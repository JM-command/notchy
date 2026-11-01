#!/usr/bin/env swift
// Génère l'icône de Notchy (AppIconSet) avec CoreGraphics.
// Usage : swift Scripts/make-icon.swift [dossier-appiconset] [--master out.png]
// Reproductible : aucune dépendance, aucun asset externe.
import AppKit
import CoreGraphics

let S: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, a])!
}

/// Squircle (superellipse) façon macOS.
func squircle(_ r: CGRect, n: CGFloat = 5) -> CGPath {
    let p = CGMutablePath()
    let steps = 360
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = r.midX + r.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = r.midY + r.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
    }
    p.closeSubpath()
    return p
}

func draw(_ ctx: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(body)

    // Ombre portée douce
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(shape); ctx.setFillColor(rgb(0x1B1F3A)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()

    // Fond : dégradé profond bleu nuit vers violet
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x7B5CFF), rgb(0x3B3FD8), rgb(0x16195A)] as CFArray, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY), options: [])

    // Halo lumineux sous la notch
    let glow = CGGradient(colorsSpace: cs, colors: [rgb(0x57F2C4, 0.55), rgb(0x57F2C4, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 640), startRadius: 0, endCenter: CGPoint(x: 512, y: 640), endRadius: 420, options: [])

    // Reflet doux en bas à gauche
    let low = CGGradient(colorsSpace: cs, colors: [rgb(0xFF8AD8, 0.35), rgb(0xFF8AD8, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(low, startCenter: CGPoint(x: 240, y: 180), startRadius: 0, endCenter: CGPoint(x: 240, y: 180), endRadius: 460, options: [])

    // La notch : forme noire suspendue au bord haut, coins du bas arrondis, petits évasements en haut
    let w: CGFloat = 520, h: CGFloat = 250, r: CGFloat = 92, fl: CGFloat = 38
    let x0 = 512 - w / 2, x1 = 512 + w / 2, top = body.maxY, bot = top - h
    let notch = CGMutablePath()
    notch.move(to: CGPoint(x: x0 - fl, y: top + 2))
    notch.addQuadCurve(to: CGPoint(x: x0, y: top - fl), control: CGPoint(x: x0, y: top + 2))
    notch.addLine(to: CGPoint(x: x0, y: bot + r))
    notch.addArc(tangent1End: CGPoint(x: x0, y: bot), tangent2End: CGPoint(x: x0 + r, y: bot), radius: r)
    notch.addLine(to: CGPoint(x: x1 - r, y: bot))
    notch.addArc(tangent1End: CGPoint(x: x1, y: bot), tangent2End: CGPoint(x: x1, y: bot + r), radius: r)
    notch.addLine(to: CGPoint(x: x1, y: top - fl))
    notch.addQuadCurve(to: CGPoint(x: x1 + fl, y: top + 2), control: CGPoint(x: x1, y: top + 2))
    notch.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x000000, 0.45))
    ctx.addPath(notch); ctx.setFillColor(rgb(0x050507)); ctx.fillPath()
    ctx.restoreGState()
    // Liseré intérieur pour détacher le noir du fond
    ctx.addPath(notch); ctx.setStrokeColor(rgb(0xFFFFFF, 0.10)); ctx.setLineWidth(3); ctx.strokePath()

    // Élément vivant : point qui pulse (halo + noyau) et barres d'égaliseur
    let mint = rgb(0x57F2C4)
    let cy = bot + h * 0.40
    let dot = CGPoint(x: x0 + 120, y: cy)
    let pulse = CGGradient(colorsSpace: cs, colors: [rgb(0x57F2C4, 0.6), rgb(0x57F2C4, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(pulse, startCenter: dot, startRadius: 0, endCenter: dot, endRadius: 90, options: [])
    ctx.setStrokeColor(rgb(0x57F2C4, 0.45)); ctx.setLineWidth(6)
    ctx.strokeEllipse(in: CGRect(x: dot.x - 52, y: dot.y - 52, width: 104, height: 104))
    ctx.setFillColor(mint)
    ctx.fillEllipse(in: CGRect(x: dot.x - 30, y: dot.y - 30, width: 60, height: 60))

    let heights: [CGFloat] = [70, 140, 100, 170, 84]
    let bw: CGFloat = 26, gap: CGFloat = 20
    let startX = x1 - 80 - CGFloat(heights.count) * bw - CGFloat(heights.count - 1) * gap
    for (i, bh) in heights.enumerated() {
        let bx = startX + CGFloat(i) * (bw + gap)
        let rect = CGRect(x: bx, y: cy - bh / 2, width: bw, height: bh)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: bw / 2, cornerHeight: bw / 2, transform: nil))
        ctx.setFillColor(mint); ctx.fillPath()
    }
    ctx.restoreGState()

    // Biseau : reflet fin sur le haut + contour intérieur
    ctx.saveGState()
    ctx.addPath(shape); ctx.setStrokeColor(rgb(0xFFFFFF, 0.22)); ctx.setLineWidth(3); ctx.strokePath()
    ctx.restoreGState()
}

func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let gc = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gc
    let ctx = gc.cgContext
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / S, y: CGFloat(size) / S)
    draw(ctx)
    return rep.representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--master") {
    try! render(size: 1024).write(to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}
let dir = args.count > 1 ? args[1] : "boringNotch/Assets.xcassets/AppIcon.appiconset"
let sizes: [(String, Int)] = [("16", 16), ("16@2x", 32), ("32", 32), ("32@2x", 64), ("128", 128), ("128@2x", 256), ("256", 256), ("256@2x", 512), ("512", 512), ("512@2x", 1024)]
var images = ""
for (i, (name, px)) in sizes.enumerated() {
    let file = "icon_\(name).png"
    try! render(size: px).write(to: URL(fileURLWithPath: "\(dir)/\(file)"))
    let base = name.replacingOccurrences(of: "@2x", with: "")
    let scale = name.hasSuffix("@2x") ? "2x" : "1x"
    images += "    {\n      \"filename\" : \"\(file)\",\n      \"idiom\" : \"mac\",\n      \"scale\" : \"\(scale)\",\n      \"size\" : \"\(base)x\(base)\"\n    }\(i < sizes.count - 1 ? "," : "")\n"
}
let json = "{\n  \"images\" : [\n\(images)  ],\n  \"info\" : {\n    \"author\" : \"xcode\",\n    \"version\" : 1\n  }\n}\n"
try! json.write(toFile: "\(dir)/Contents.json", atomically: true, encoding: .utf8)
print("Icône générée dans \(dir)")
