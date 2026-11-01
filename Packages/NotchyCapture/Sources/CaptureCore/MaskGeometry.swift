//
//  MaskGeometry.swift
//  Notchy
//
//  Passage des boîtes normalisées de Vision (origine en bas à gauche, 0...1) vers des rectangles en pixels
//  (origine en haut à gauche), avec une marge pour couvrir les jambages et l'anticrénelage.
//

import CoreGraphics

public enum MaskGeometry {
    public static func pixelRect(fromNormalized box: CGRect, imageWidth: Int, imageHeight: Int, padding: CGFloat = 3) -> CGRect {
        let w = CGFloat(imageWidth), h = CGFloat(imageHeight)
        let raw = CGRect(x: box.minX * w, y: (1 - box.maxY) * h, width: box.width * w, height: box.height * h)
        return raw.insetBy(dx: -padding, dy: -padding).intersection(CGRect(x: 0, y: 0, width: w, height: h))
    }
}
