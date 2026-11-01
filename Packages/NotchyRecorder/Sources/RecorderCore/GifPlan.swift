//
//  GifPlan.swift
//  Notchy
//
//  Calcul pur d'un export GIF : fréquence, délai, instants des images, dimensions.
//  Le délai GIF est en centièmes de seconde : on le arrondit d'abord, les instants en découlent.
//

import Foundation

public enum GifFPS: Int, Codable, CaseIterable, Identifiable, Sendable {
    case ten = 10, fifteen = 15, twenty = 20
    public var id: Int { rawValue }
    public var title: String { "\(rawValue) i/s" }
}

public enum GifWidth: Int, Codable, CaseIterable, Identifiable, Sendable {
    case w480 = 480, w720 = 720, w960 = 960
    public var id: Int { rawValue }
    public var title: String { "\(rawValue) px" }
}

public struct GifPlan: Equatable, Sendable {
    /// Plafond d'images : au-delà, la fréquence baisse pour garder un GIF raisonnable.
    public static let maxFrames = 900

    public let delay: TimeInterval
    public let times: [TimeInterval]
    public let width: Int
    public let height: Int

    public var frameCount: Int { times.count }
    /// Fréquence effective après arrondi du délai et plafond.
    public var effectiveFPS: Double { delay > 0 ? 1 / delay : 0 }

    public init(duration: TimeInterval, sourceWidth: Double, sourceHeight: Double, fps: GifFPS, maxWidth: GifWidth) {
        var delay = (100.0 / Double(fps.rawValue)).rounded() / 100
        let d = max(0, duration)
        if d > 0, Int(d / delay) > Self.maxFrames {
            delay = (d / Double(Self.maxFrames) * 100).rounded(.up) / 100
        }
        delay = max(0.02, delay)
        let count = max(1, Int(d / delay))
        self.delay = delay
        self.times = (0..<count).map { Double($0) * delay }

        let (w, h) = Self.dimensions(sourceWidth: sourceWidth, sourceHeight: sourceHeight, maxWidth: maxWidth.rawValue)
        self.width = w
        self.height = h
    }

    /// Jamais d'agrandissement, dimensions paires, proportions conservées.
    public static func dimensions(sourceWidth: Double, sourceHeight: Double, maxWidth: Int) -> (Int, Int) {
        guard sourceWidth > 0, sourceHeight > 0 else { return (2, 2) }
        let w = min(Double(maxWidth), sourceWidth)
        let h = w * sourceHeight / sourceWidth
        func even(_ v: Double) -> Int { max(2, Int(v.rounded()) / 2 * 2) }
        return (even(w), even(h))
    }

    /// Fichier terminé : "Notchy ... .gif" depuis le nom du MP4.
    public static func gifName(forVideoNamed name: String) -> String {
        ((name as NSString).deletingPathExtension) + ".gif"
    }

    /// Estimation d'avancement 0...1.
    public static func progress(done: Int, total: Int) -> Double {
        total > 0 ? min(1, Double(done) / Double(total)) : 0
    }
}
