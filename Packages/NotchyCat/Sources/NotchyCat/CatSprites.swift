import Foundation
import CoreGraphics

/// Grille de pixels monochrome (blanc + alpha), teintable côté SwiftUI.
struct PixelGrid {
    let width: Int
    let height: Int
    private(set) var cells: [Bool]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        cells = Array(repeating: false, count: width * height)
    }

    mutating func set(_ x: Int, _ y: Int, _ on: Bool = true) {
        guard x >= 0, y >= 0, x < width, y < height else { return }
        cells[y * width + x] = on
    }

    mutating func fill(x: ClosedRange<Int>, y: ClosedRange<Int>) {
        for yy in y { for xx in x { set(xx, yy) } }
    }

    func cgImage(scale: Int) -> CGImage {
        let w = width * scale, h = height * scale
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w where cells[(y / scale) * width + (x / scale)] {
                let i = (y * w + x) * 4
                data[i] = 255; data[i + 1] = 255; data[i + 2] = 255; data[i + 3] = 255
            }
        }
        let provider = CGDataProvider(data: Data(data) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

/// Sprites originaux du chat, dessinés par code (aucun asset externe).
public enum CatSprites {
    public static let gridWidth = 22
    public static let gridHeight = 13
    public static let runFrameCount = 8
    public static let restFrameCount = 2
    static let scale = 4

    public static let run: [CGImage] = (0..<runFrameCount).map { runGrid($0).cgImage(scale: scale) }
    public static let rest: [CGImage] = (0..<restFrameCount).map { restGrid($0).cgImage(scale: scale) }

    // MARK: Course (chat de profil, tourné vers la droite)

    static func runGrid(_ index: Int) -> PixelGrid {
        var g = PixelGrid(width: gridWidth, height: gridHeight)
        let phase = Double(index) / Double(runFrameCount)
        let tau = 2 * Double.pi
        let bob = sin(2 * tau * phase) > 0.3 ? -1 : 0

        g.fill(x: 5...14, y: (5 + bob)...(8 + bob))          // corps
        g.fill(x: 14...18, y: (3 + bob)...(7 + bob))         // tête
        g.set(14, 2 + bob); g.set(18, 2 + bob)               // oreilles
        g.set(19, 5 + bob); g.set(19, 6 + bob)               // museau
        g.set(17, 4 + bob, false)                            // œil

        for j in 1...5 {                                     // queue ondulante
            let y = 4 + bob + Int((1.6 * sin(tau * phase + Double(j) * 0.9)).rounded())
            g.set(5 - j, max(0, y))
        }

        // pattes : (hanche x, décalage de phase)
        for (hip, off) in [(5, 0.0), (7, 0.1), (12, 0.5), (14, 0.6)] {
            let p = tau * (phase + off)
            let dx = Int((2.0 * sin(p)).rounded())
            let lift = cos(p) > 0.4 ? 1 : 0
            g.set(hip, 9 + bob)
            g.set(hip + dx / 2, 10)
            g.set(hip + dx, 11 - lift)
        }
        return g
    }

    // MARK: Repos (chat couché, respiration)

    static func restGrid(_ index: Int) -> PixelGrid {
        var g = PixelGrid(width: gridWidth, height: gridHeight)
        let breath = index % 2 == 0 ? 0 : -1
        g.fill(x: 4...14, y: (8 + breath)...11)              // corps en boule
        g.fill(x: 14...18, y: 6...11)                        // tête
        g.set(14, 5); g.set(18, 5)                           // oreilles
        g.set(16, 8, false); g.set(17, 8, false)             // yeux fermés
        g.set(3, 11); g.set(2, 11)                           // queue
        if index % 2 == 0 { g.set(2, 10) } else { g.set(1, 11) }
        return g
    }
}
