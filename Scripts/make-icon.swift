#!/usr/bin/env swift
// Génère l'icône de Notchy (AppIconSet) avec CoreGraphics.
// Sujet : la notch noire en relief, anneau de quota et point de statut dedans, trois cartes (capture, fichier, vidéo) qui dépassent.
// Usage : swift Scripts/make-icon.swift [dossier-appiconset] [--master out.png]
// Reproductible : aucune dépendance, aucun asset externe.
import AppKit
import CoreGraphics

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [CGFloat((h >> 16) & 255)/255, CGFloat((h >> 8) & 255)/255, CGFloat(h & 255)/255, a])! }
func squircle(_ r: CGRect, n: CGFloat = 5) -> CGPath {
    let p = CGMutablePath()
    for i in 0...360 { let t = CGFloat(i)/360*2 * .pi; let c = cos(t), s = sin(t)
        let x = r.midX + r.width/2 * (c<0 ? -1:1) * pow(abs(c), 2/n), y = r.midY + r.height/2 * (s<0 ? -1:1) * pow(abs(s), 2/n)
        i == 0 ? p.move(to: CGPoint(x:x,y:y)) : p.addLine(to: CGPoint(x:x,y:y)) }
    p.closeSubpath(); return p }
let body = CGRect(x:100,y:100,width:824,height:824)
func notch(cx: CGFloat = 512, w: CGFloat, h: CGFloat, r: CGFloat, fl: CGFloat = 38) -> CGPath {
    let x0 = cx-w/2, x1 = cx+w/2, top = body.maxY, bot = top-h, p = CGMutablePath()
    p.move(to: CGPoint(x:x0-fl,y:top+2)); p.addQuadCurve(to: CGPoint(x:x0,y:top-fl), control: CGPoint(x:x0,y:top+2))
    p.addLine(to: CGPoint(x:x0,y:bot+r)); p.addArc(tangent1End: CGPoint(x:x0,y:bot), tangent2End: CGPoint(x:x0+r,y:bot), radius: r)
    p.addLine(to: CGPoint(x:x1-r,y:bot)); p.addArc(tangent1End: CGPoint(x:x1,y:bot), tangent2End: CGPoint(x:x1,y:bot+r), radius: r)
    p.addLine(to: CGPoint(x:x1,y:top-fl)); p.addQuadCurve(to: CGPoint(x:x1+fl,y:top+2), control: CGPoint(x:x1,y:top+2)); p.closeSubpath(); return p }
func lin(_ c: CGContext, _ cols: [UInt32], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: cs, colors: cols.map{rgb($0)} as CFArray, locations: nil)!; c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
func rad(_ c: CGContext, _ col: UInt32, _ a: CGFloat, at p: CGPoint, r: CGFloat) {
    let g = CGGradient(colorsSpace: cs, colors: [rgb(col,a), rgb(col,0)] as CFArray, locations: [0,1])!
    c.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: []) }
func base(_ c: CGContext, shadow: CGFloat = 0.3, _ inner: (CGContext) -> Void, rim: CGFloat = 0.2) {
    let s = squircle(body)
    c.saveGState(); c.setShadow(offset: CGSize(width:0,height:-14), blur: 28, color: rgb(0,shadow)); c.addPath(s); c.setFillColor(rgb(0x888888)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(s); c.clip(); inner(c); c.restoreGState()
    c.addPath(s); c.setStrokeColor(rgb(0xFFFFFF, rim)); c.setLineWidth(3); c.strokePath() }
func fillNotch(_ c: CGContext, _ p: CGPath, _ col: UInt32, edge: CGFloat = 0.1) {
    c.saveGState(); c.setShadow(offset: CGSize(width:0,height:-10), blur: 22, color: rgb(0,0.35)); c.addPath(p); c.setFillColor(rgb(col)); c.fillPath(); c.restoreGState()
    c.addPath(p); c.setStrokeColor(rgb(0xFFFFFF, edge)); c.setLineWidth(3); c.strokePath() }
func rr(_ c: CGContext, _ r: CGRect, _ col: CGColor) { c.addPath(CGPath(roundedRect: r, cornerWidth: r.width/2, cornerHeight: r.width/2, transform: nil)); c.setFillColor(col); c.fillPath() }


let T = body.maxY
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func circle(_ c: CGContext, _ ctr: CGPoint, _ r: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: ctr.x-r, y: ctr.y-r, width: 2*r, height: 2*r), transform: nil) }
// relief commun : reflet haut, ombre interne bas, liseré lumineux
func lighting(_ c: CGContext, strength: CGFloat = 1) {
    c.saveGState()
    let hi = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF, 0.38*strength), rgb(0xFFFFFF, 0)] as CFArray, locations: nil)!
    c.drawLinearGradient(hi, start: P(512, T), end: P(512, T-330), options: [])
    let lo = CGGradient(colorsSpace: cs, colors: [rgb(0x000000, 0), rgb(0x000000, 0.28*strength)] as CFArray, locations: nil)!
    c.drawLinearGradient(lo, start: P(512, body.minY+260), end: P(512, body.minY), options: [])
    c.restoreGState() }
func relief(_ c: CGContext, strength: CGFloat = 1) {
    let s = squircle(body)
    c.saveGState(); c.addPath(squircle(body.insetBy(dx: 5, dy: 5))); c.setStrokeColor(rgb(0xFFFFFF, 0.42)); c.setLineWidth(3); c.strokePath(); c.restoreGState()
    c.addPath(s); c.setStrokeColor(rgb(0x000000, 0.18)); c.setLineWidth(2); c.strokePath() }
func base2(_ c: CGContext, _ inner: (CGContext) -> Void, strength: CGFloat = 1) {
    let s = squircle(body)
    c.saveGState(); c.setShadow(offset: CGSize(width:0,height:-16), blur: 32, color: rgb(0,0.35)); c.addPath(s); c.setFillColor(rgb(0x888888)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(s); c.clip(); inner(c); c.restoreGState()
    relief(c, strength: strength) }
// noir brillant : dégradé, reflet spéculaire, lumière de bord en bas
func glossBlack(_ c: CGContext, _ p: CGPath, y0: CGFloat, y1: CGFloat, rim: UInt32 = 0x6C7BFF) {
    c.saveGState(); c.setShadow(offset: CGSize(width:0,height:-18), blur: 34, color: rgb(0,0.5)); c.addPath(p); c.setFillColor(rgb(0x0A0B10)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(p); c.clip()
    lin(c, [0x3A3D4C, 0x15171F, 0x06070A], from: P(512,y0), to: P(512,y1))
    rad(c, rim, 0.42, at: P(512, y1-30), r: 330)
    c.restoreGState()
    c.saveGState(); c.addPath(p); c.clip()
    let sp = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF,0.40), rgb(0xFFFFFF,0)] as CFArray, locations: nil)!
    c.drawLinearGradient(sp, start: P(512,y0), end: P(512,y0-(y0-y1)*0.55), options: [])
    c.restoreGState()
    c.addPath(p); c.setStrokeColor(rgb(0xFFFFFF,0.22)); c.setLineWidth(3); c.strokePath() }
func glowDot(_ c: CGContext, _ ctr: CGPoint, _ r: CGFloat, _ col: UInt32, _ mid: UInt32) {
    c.saveGState(); c.setShadow(offset: .zero, blur: 46, color: rgb(col, 0.95)); c.addPath(circle(c, ctr, r)); c.setFillColor(rgb(col)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(circle(c, ctr, r)); c.clip()
    let g = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF), rgb(col), rgb(mid)] as CFArray, locations: [0, 0.45, 1])!
    c.drawRadialGradient(g, startCenter: P(ctr.x-r*0.2, ctr.y+r*0.25), startRadius: 0, endCenter: ctr, endRadius: r*1.05, options: [])
    c.restoreGState()
    c.addPath(circle(c, P(ctr.x-r*0.32, ctr.y+r*0.42), r*0.2)); c.setFillColor(rgb(0xFFFFFF,0.95)); c.fillPath() }
func mascot(_ c: CGContext, col: UInt32, mid: UInt32, rim: UInt32) {
    let n = notch(w: 600, h: 440, r: 220, fl: 40)
    glossBlack(c, n, y0: T, y1: T-440, rim: rim)
    glowDot(c, P(512-108, T-190), 60, col, mid); glowDot(c, P(512+108, T-190), 60, col, mid)
    let sm = CGMutablePath(); sm.addArc(center: P(512, T-262), radius: 70, startAngle: 208 * .pi/180, endAngle: 332 * .pi/180, clockwise: false)
    c.saveGState(); c.setShadow(offset: .zero, blur: 30, color: rgb(col, 0.9)); c.addPath(sm); c.setStrokeColor(rgb(col)); c.setLineWidth(24); c.setLineCap(.round); c.strokePath(); c.restoreGState()
    c.addPath(sm); c.setStrokeColor(rgb(0xFFFFFF,0.6)); c.setLineWidth(8); c.setLineCap(.round); c.strokePath() }
func bevel(_ c: CGContext, _ p: CGPath, w: CGFloat = 12, hi: CGFloat = 0.6, lo: CGFloat = 0.4, eo: Bool = false) {
    c.saveGState(); if eo { c.addPath(p); c.clip(using: .evenOdd) } else { c.addPath(p); c.clip() }
    c.saveGState(); c.translateBy(x: 0, y: -w*0.4); c.addPath(p); c.setStrokeColor(rgb(0xFFFFFF, hi)); c.setLineWidth(w); c.strokePath(); c.restoreGState()
    c.saveGState(); c.translateBy(x: 0, y: w*0.4); c.addPath(p); c.setStrokeColor(rgb(0x000000, lo)); c.setLineWidth(w); c.strokePath(); c.restoreGState()
    c.restoreGState() }
func grain(_ c: CGContext) {
    var s: UInt64 = 88172645463325252
    func nx() -> CGFloat { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return CGFloat(s % 100000)/100000 }
    c.saveGState(); c.addPath(squircle(body)); c.clip()
    for i in 0..<14000 { let x = 100 + nx()*824, y = 100 + nx()*824
        c.setFillColor(rgb(i % 2 == 0 ? 0xFFFFFF : 0x000000, 0.035)); c.fill(CGRect(x: x, y: y, width: 2, height: 2)) }
    c.restoreGState() }
func base5(_ c: CGContext, _ inner: (CGContext) -> Void, strength: CGFloat = 1) {
    base2(c, inner, strength: strength); grain(c) }
func roundedPoly(_ pts: [CGPoint], r: CGFloat) -> CGPath {
    let p = CGMutablePath(); let n = pts.count
    p.move(to: P((pts[0].x+pts[n-1].x)/2, (pts[0].y+pts[n-1].y)/2))
    for i in 0..<n { p.addArc(tangent1End: pts[i], tangent2End: pts[(i+1)%n], radius: r) }
    p.closeSubpath(); return p }
func glass(_ c: CGContext, _ p: CGPath, _ top: UInt32, _ bot: UInt32, y0: CGFloat, y1: CGFloat, shadow: Bool = true) {
    if shadow { c.saveGState(); c.setShadow(offset: CGSize(width:0,height:-14), blur: 26, color: rgb(0,0.4)); c.addPath(p); c.setFillColor(rgb(bot)); c.fillPath(); c.restoreGState() }
    c.saveGState(); c.addPath(p); c.clip()
    lin(c, [top, bot], from: P(512,y0), to: P(512,y1))
    let sp = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF,0.55), rgb(0xFFFFFF,0)] as CFArray, locations: nil)!
    c.drawLinearGradient(sp, start: P(512,y0), end: P(512, y0 - (y0-y1)*0.5), options: [])
    c.restoreGState()
    bevel(c, p, w: 10, hi: 0.7, lo: 0.3) }

// 1 : poche de cartes
// glyphe centré sur la partie visible de sa carte (mesuré avec --measure), dans le repère de la carte
let cardW: CGFloat = 260, cardH: CGFloat = 380
struct CardSpec { let ctr: CGPoint; let ang: CGFloat; let top: UInt32; let bot: UInt32; let glyph: Int; let g: CGPoint }
var cards: [CardSpec] = [
    CardSpec(ctr: P(330, 380), ang: 0.20, top: 0xFFB09A, bot: 0xF0503F, glyph: 0, g: P(-19, -14.5)),
    CardSpec(ctr: P(694, 380), ang: -0.20, top: 0xFFE58A, bot: 0xF2A71B, glyph: 2, g: P(19.5, -14.5)),
    CardSpec(ctr: P(512, 340), ang: 0, top: 0x9BF6DC, bot: 0x15B592, glyph: 1, g: P(0, -11.8))]
let cardRect = CGRect(x: -cardW/2, y: -cardH/2, width: cardW, height: cardH)
func cardPath() -> CGPath { CGPath(roundedRect: cardRect, cornerWidth: 40, cornerHeight: 40, transform: nil) }
func drawGlyph(_ c: CGContext, _ glyph: Int, alpha: CGFloat = 0.9) {
    c.setStrokeColor(rgb(0xFFFFFF, alpha)); c.setFillColor(rgb(0xFFFFFF, alpha)); c.setLineWidth(16); c.setLineCap(.round); c.setLineJoin(.round)
    switch glyph {
    case 0: for (sx,sy) in [(-1.0,1.0),(1.0,1.0),(-1.0,-1.0),(1.0,-1.0)] { let x = CGFloat(sx)*52, y = CGFloat(sy)*52
        c.move(to: P(x - CGFloat(sx)*30, y)); c.addLine(to: P(x, y)); c.addLine(to: P(x, y - CGFloat(sy)*30)); c.strokePath() }
    case 1: c.addRect(CGRect(x: -48, y: -60, width: 96, height: 120)); c.strokePath(); c.move(to: P(-22,15)); c.addLine(to: P(22,15)); c.move(to: P(-22,-15)); c.addLine(to: P(22,-15)); c.strokePath()
    default: c.move(to: P(-34,52)); c.addLine(to: P(-34,-52)); c.addLine(to: P(46,0)); c.closePath(); c.fillPath() } }
func card(_ c: CGContext, _ k: CardSpec) {
    c.saveGState(); c.translateBy(x: k.ctr.x, y: k.ctr.y); c.rotate(by: k.ang)
    glass(c, cardPath(), k.top, k.bot, y0: cardH/2, y1: -cardH/2)
    c.saveGState(); c.translateBy(x: k.g.x, y: k.g.y); drawGlyph(c, k.glyph); c.restoreGState()
    c.restoreGState() }
let iconNotch = notch(w: 660, h: 420, r: 190, fl: 44)
func i1(_ c: CGContext, content: (CGContext) -> Void, glowCol: UInt32) { base5(c, { c in
    lin(c, [0x9A86FF, 0x5559E8, 0x2A2D9A], from: P(300,T), to: P(700,body.minY))
    rad(c, 0xBFE6FF, 0.4, at: P(300,780), r: 420); rad(c, 0xFF9AD5, 0.3, at: P(800,170), r: 380)
    lighting(c)
    for k in cards { card(c, k) }
    let n = iconNotch
    glossBlack(c, n, y0: T, y1: T-420, rim: 0x7C8CFF)
    // lèvre de poche : fente lumineuse sous l'encoche
    c.saveGState(); c.addPath(n); c.clip(); c.translateBy(x: 0, y: 10); c.addPath(n); c.setStrokeColor(rgb(0xFFFFFF,0.18)); c.setLineWidth(8); c.strokePath(); c.restoreGState()
    c.saveGState(); c.addPath(n); c.clip(); rad(c, glowCol, 0.35, at: P(512, T-225), r: 320); content(c); c.restoreGState()
    bevel(c, n, w: 14, hi: 0.35, lo: 0.5) }) }
func glowStroke(_ c: CGContext, _ p: CGPath, col: UInt32, w: CGFloat, cap: CGLineCap = .round) {
    c.saveGState(); c.setShadow(offset: .zero, blur: 36, color: rgb(col, 0.95)); c.addPath(p); c.setStrokeColor(rgb(col)); c.setLineWidth(w); c.setLineCap(cap); c.setLineJoin(.round); c.strokePath(); c.restoreGState() }
func cA(_ c: CGContext) {
    let ctr = P(410, T-225)
    c.addPath(circle(c, ctr, 119)); c.setStrokeColor(rgb(0xFFFFFF, 0.12)); c.setLineWidth(40); c.strokePath()
    let arc = CGMutablePath(); arc.addArc(center: ctr, radius: 119, startAngle: .pi/2, endAngle: .pi/2 - 4.3, clockwise: true)
    glowStroke(c, arc, col: 0x5BF5CB, w: 40)
    glowDot(c, P(655, T-225), 42, 0x4DFF88, 0x12A64A) }
func iA(_ c: CGContext) { i1(c, content: cA, glowCol: 0x5BF5CB) }

let S: CGFloat = 1024
func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let gc = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gc
    let ctx = gc.cgContext
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / S, y: CGFloat(size) / S)
    iA(ctx)
    return rep.representation(using: .png, properties: [:])!
}

// --measure : centroïde de la partie visible de chaque carte vs centroïde du glyphe (px, repère monde)
func maskCentroid(_ draw: (CGContext) -> Void) -> CGPoint {
    let n = 1024
    let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    c.setFillColor(gray: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: n, height: n)); draw(c)
    let d = c.data!.assumingMemoryBound(to: UInt8.self)
    var sx = 0.0, sy = 0.0, sw = 0.0
    for y in 0..<n { for x in 0..<n { let w = Double(d[(n-1-y)*n + x]); if w > 0 { sx += w*(Double(x)+0.5); sy += w*(Double(y)+0.5); sw += w } } }
    return CGPoint(x: sx/sw, y: sy/sw) }
func measure() {
    for (i, k) in cards.enumerated() {
        let place = { (c: CGContext) in c.translateBy(x: k.ctr.x, y: k.ctr.y); c.rotate(by: k.ang) }
        let vis = maskCentroid { c in
            c.saveGState(); place(c); c.addPath(cardPath()); c.setFillColor(gray: 1, alpha: 1); c.fillPath(); c.restoreGState()
            c.addPath(iconNotch); c.setFillColor(gray: 0, alpha: 1); c.fillPath()
            if i < 2 { let m = cards[2]; c.saveGState(); c.translateBy(x: m.ctr.x, y: m.ctr.y); c.addPath(cardPath()); c.fillPath(); c.restoreGState() } }
        func ink(_ g: CGPoint) -> CGPoint { maskCentroid { c in c.saveGState(); place(c); c.translateBy(x: g.x, y: g.y); drawGlyph(c, k.glyph, alpha: 1); c.restoreGState() } }
        let i0 = ink(.zero), dx = vis.x - i0.x, dy = vis.y - i0.y
        let a = -k.ang   // monde -> repère carte
        let g = P(dx*cos(a) - dy*sin(a), dx*sin(a) + dy*cos(a))
        let i1 = ink(k.g)   // glyphe tel que codé dans `cards`
        print("carte \(i) idéal g = P(\(String(format: "%.1f", g.x)), \(String(format: "%.1f", g.y)))  visible=(\(String(format: "%.1f", vis.x)), \(String(format: "%.1f", vis.y)))  glyphe=(\(String(format: "%.1f", i1.x)), \(String(format: "%.1f", i1.y)))  écart=(\(String(format: "%.2f", i1.x-vis.x)), \(String(format: "%.2f", i1.y-vis.y))) px")
    } }

// --variant N sortie.png : glyphes latéraux centrés sur la boîte englobante de la zone visible, dans le repère de la carte,
// puis décalés de N px vers l'intérieur (axe x de la carte). N'écrit que le master.
func bboxCentre(_ draw: (CGContext) -> Void) -> CGPoint {
    let n = 1024
    let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    c.setFillColor(gray: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: n, height: n)); c.translateBy(x: 512, y: 512); draw(c)
    let d = c.data!.assumingMemoryBound(to: UInt8.self)
    var x0 = n, x1 = -1, y0 = n, y1 = -1
    for y in 0..<n { for x in 0..<n where d[(n-1-y)*n + x] > 127 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
    if ProcessInfo.processInfo.environment["DBG"] != nil { print("bbox x \(x0-512)...\(x1-512) y \(y0-512)...\(y1-512)") }
    return P(CGFloat(x0 + x1 + 1)/2 - 512, CGFloat(y0 + y1 + 1)/2 - 512) }
func variant(inward: CGFloat) {
    var out = cards
    for i in 0..<2 {
        let k = cards[i]
        let vis = bboxCentre { c in
            c.saveGState(); c.addPath(cardPath()); c.setFillColor(gray: 1, alpha: 1); c.fillPath(); c.restoreGState()
            c.saveGState(); c.rotate(by: -k.ang); c.translateBy(x: -k.ctr.x, y: -k.ctr.y)
            c.addPath(iconNotch); c.setFillColor(gray: 0, alpha: 1); c.fillPath()
            let m = cards[2]; c.translateBy(x: m.ctr.x, y: m.ctr.y); c.addPath(cardPath()); c.fillPath(); c.restoreGState() }
        let ink = bboxCentre { c in c.setStrokeColor(gray: 1, alpha: 1); c.setFillColor(gray: 1, alpha: 1); drawGlyph(c, k.glyph) }
        let sign: CGFloat = i == 0 ? 1 : -1
        let g = P(vis.x - ink.x + sign*inward, vis.y - ink.y)
        print("carte \(i) boîte visible=(\(String(format: "%.1f", vis.x)), \(String(format: "%.1f", vis.y))) glyphe=(\(String(format: "%.1f", ink.x)), \(String(format: "%.1f", ink.y))) g=P(\(String(format: "%.1f", g.x)), \(String(format: "%.1f", g.y))) (+\(Int(inward)) vers l'intérieur)")
        out[i] = CardSpec(ctr: k.ctr, ang: k.ang, top: k.top, bot: k.bot, glyph: k.glyph, g: g) }
    cards = out }

// --group N sortie.png : cartes de côté en miroir exact. Chaque carte est un groupe (rectangle + glyphe en coordonnées locales
// (lx, ly) depuis le centre du rectangle), tourné d'un bloc. Glyphe gauche à lx = -(11+N), droit à +(11+N), triangle +6 vers la pointe.
func group(out N: CGFloat) {
    let k0 = cards[0]
    // ly : milieu vertical de la zone visible sous la notch, dans la colonne centrale du glyphe
    let lxL = -(11 + N)
    let strip = bboxYCentre(k0, x0: lxL - 8, x1: lxL + 8)
    var out = cards
    for i in 0..<2 {
        let k = cards[i]
        let ink = bboxCentre { c in c.setStrokeColor(gray: 1, alpha: 1); c.setFillColor(gray: 1, alpha: 1); drawGlyph(c, k.glyph) }
        let lx = i == 0 ? lxL : -lxL, optical: CGFloat = k.glyph == 2 ? 6 : 0
        let g = P(lx + optical - ink.x, strip - ink.y)
        print("carte \(i == 0 ? "gauche" : "droite") (lx, ly) = (\(String(format: "%.1f", lx + optical)), \(String(format: "%.1f", strip))) g=P(\(String(format: "%.1f", g.x)), \(String(format: "%.1f", g.y)))")
        out[i] = CardSpec(ctr: k.ctr, ang: k.ang, top: k.top, bot: k.bot, glyph: k.glyph, g: g) }
    cards = out }
func bboxYCentre(_ k: CardSpec, x0: CGFloat, x1: CGFloat) -> CGFloat {
    bboxCentre { c in
        c.saveGState(); c.clip(to: CGRect(x: x0, y: -512, width: x1 - x0, height: 1024))
        c.addPath(cardPath()); c.setFillColor(gray: 1, alpha: 1); c.fillPath()
        c.rotate(by: -k.ang); c.translateBy(x: -k.ctr.x, y: -k.ctr.y)
        c.addPath(iconNotch); c.setFillColor(gray: 0, alpha: 1); c.fillPath()
        let m = cards[2]; c.translateBy(x: m.ctr.x, y: m.ctr.y); c.addPath(cardPath()); c.fillPath(); c.restoreGState() }.y }

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--group") { group(out: CGFloat(Double(args[i + 1])!)); try! render(size: 1024).write(to: URL(fileURLWithPath: args[i + 2])); exit(0) }
if let i = args.firstIndex(of: "--variant") { variant(inward: CGFloat(Double(args[i + 1])!)); try! render(size: 1024).write(to: URL(fileURLWithPath: args[i + 2])); exit(0) }
if args.contains("--measure") { measure(); exit(0) }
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
