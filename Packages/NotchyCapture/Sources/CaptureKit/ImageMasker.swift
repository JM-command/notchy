//
//  ImageMasker.swift
//  Notchy
//
//  Noircit des zones d'une image. Aplat opaque plutôt que flou : un flou léger se reconstruit, un aplat non.
//

import CoreGraphics

public enum ImageMasker {
    /// `rects` en pixels, origine en haut à gauche.
    public static func blackout(_ image: CGImage, rects: [CGRect]) -> CGImage? {
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: info) ?? CGContext(data: nil, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: info)
        else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        for r in rects {
            // CGContext a l'origine en bas à gauche.
            ctx.fill(CGRect(x: r.minX, y: CGFloat(image.height) - r.maxY, width: r.width, height: r.height))
        }
        return ctx.makeImage()
    }
}
