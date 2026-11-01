import CoreGraphics
import XCTest
@testable import CaptureCore

/// Images synthétiques : une longue page de blocs "texte" pseudo-aléatoires, fenêtrée comme le ferait une capture défilante.
final class ScrollStitchTests: XCTestCase {

    private struct LCG {
        var state: UInt64
        mutating func next(_ bound: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(bound))
        }
    }

    private func bitmap(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage {
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
        draw(ctx)
        return ctx.makeImage()!
    }

    private func page(width: Int = 300, height: Int, seed: UInt64 = 7) -> CGImage {
        var rng = LCG(state: seed)
        return bitmap(width: width, height: height) { ctx in
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            var y = 6
            while y < height - 10 {
                var x = 12
                while x < width - 20 {
                    let w = 6 + rng.next(40), shade = CGFloat(rng.next(120)) / 255
                    ctx.setFillColor(CGColor(srgbRed: shade, green: shade, blue: shade + 0.1, alpha: 1))
                    ctx.fill(CGRect(x: x, y: y, width: w, height: 8))
                    x += w + 4 + rng.next(10)
                }
                y += 14 + rng.next(6)
            }
        }
    }

    private func window(of page: CGImage, top: Int, height: Int) -> CGImage {
        page.cropping(to: CGRect(x: 0, y: top, width: page.width, height: height))!
    }

    private func pixels(_ image: CGImage) -> [UInt8] {
        let f = ScrollFrameAnalyzer.frame(for: image)!
        var out: [UInt8] = []
        for y in 0..<image.height {
            for x in 0..<image.width {
                let o = y * f.bytesPerRow + x * 4
                out += [f.bytes[o + f.redOffset], f.bytes[o + f.greenOffset], f.bytes[o + f.blueOffset]]
            }
        }
        return out
    }

    func testMatcherFindsShift() {
        let p = page(height: 1000)
        let a = ScrollFrameMatcher.samples(of: window(of: p, top: 0, height: 400))!
        let b = ScrollFrameMatcher.samples(of: window(of: p, top: 130, height: 400))!
        let match = ScrollFrameMatcher.match(previous: a, current: b)
        XCTAssertEqual(match?.shift, 130)
    }

    func testMatcherNegativeShiftWhenScrollingBack() {
        let p = page(height: 1000)
        let a = ScrollFrameMatcher.samples(of: window(of: p, top: 200, height: 400))!
        let b = ScrollFrameMatcher.samples(of: window(of: p, top: 120, height: 400))!
        XCTAssertEqual(ScrollFrameMatcher.match(previous: a, current: b)?.shift, -80)
    }

    func testIdenticalFramesMeanNoMovement() {
        let p = page(height: 600)
        let s = ScrollFrameMatcher.samples(of: window(of: p, top: 0, height: 400))!
        XCTAssertEqual(ScrollFrameMatcher.match(previous: s, current: s)?.shift, 0)
    }

    func testStitchReproducesThePageWithoutDuplicates() {
        let full = page(height: 1450)
        let stitcher = ScrollStitcher(firstFrame: window(of: full, top: 0, height: 400))
        var outcomes: [ScrollStitcher.Outcome] = []
        for top in stride(from: 150, through: 1050, by: 150) {
            outcomes.append(stitcher.add(window(of: full, top: top, height: 400)))
        }
        let result = stitcher.finish()
        XCTAssertEqual(outcomes, Array(repeating: .appended, count: 7))
        XCTAssertEqual(result.width, 300)
        XCTAssertEqual(result.height, 1450, "hauteur finale = page d'origine")
        XCTAssertEqual(pixels(result), pixels(full), "aucune ligne dupliquée ni manquante")
    }

    func testIrregularScrollStepsStillStitchExactly() {
        let full = page(height: 1300, seed: 21)
        let tops = [0, 90, 260, 300, 520, 700, 705, 900]
        let stitcher = ScrollStitcher(firstFrame: window(of: full, top: tops[0], height: 400))
        for top in tops.dropFirst() { stitcher.add(window(of: full, top: top, height: 400)) }
        let result = stitcher.finish()
        XCTAssertEqual(result.height, 1300)
        XCTAssertEqual(pixels(result), pixels(full))
    }

    func testScrollingBackThenForwardAddsNothingTwice() {
        let full = page(height: 1000, seed: 3)
        let stitcher = ScrollStitcher(firstFrame: window(of: full, top: 0, height: 400))
        for top in [150, 300, 150, 300, 450, 600] { stitcher.add(window(of: full, top: top, height: 400)) }
        let result = stitcher.finish()
        XCTAssertEqual(result.height, 1000)
        XCTAssertEqual(pixels(result), pixels(full))
    }

    func testStaticFrameAppendsNothing() {
        let full = page(height: 600)
        let first = window(of: full, top: 0, height: 400)
        let stitcher = ScrollStitcher(firstFrame: first)
        XCTAssertEqual(stitcher.add(first), .noMovement)
        XCTAssertEqual(stitcher.finish().height, 400)
    }
}

final class ScrollNormalizationTests: XCTestCase {
    /// Rendu 16 bits flottant (gamut étendu), refusé tel quel par l'analyseur.
    private func wideImage(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage {
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.extendedSRGB)!, bitmapInfo: info)!
        draw(ctx)
        return ctx.makeImage()!
    }

    func testWideGamutFramesAreConvertedAndStitched() {
        let full = wideImage(width: 300, height: 1000) { ctx in
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 1000))
            var state: UInt64 = 5
            for row in 0..<60 {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                let w = 40 + Int((state >> 33) % 180), shade = CGFloat((state >> 20) % 100) / 255
                ctx.setFillColor(CGColor(srgbRed: shade, green: shade, blue: shade, alpha: 1))
                ctx.fill(CGRect(x: 10, y: row * 16 + 4, width: w, height: 9))
            }
        }
        XCTAssertNil(ScrollFrameAnalyzer.frame(for: full), "précondition : format non pris en charge tel quel")
        let stitcher = ScrollStitcher(firstFrame: full.cropping(to: CGRect(x: 0, y: 0, width: 300, height: 400))!)
        for top in [150, 300, 450, 600] {
            stitcher.add(full.cropping(to: CGRect(x: 0, y: top, width: 300, height: 400))!)
        }
        XCTAssertEqual(stitcher.finish().height, 1000)
    }
}
