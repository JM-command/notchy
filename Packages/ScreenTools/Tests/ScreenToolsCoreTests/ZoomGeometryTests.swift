import XCTest
@testable import ScreenToolsCore

final class ZoomGeometryTests: XCTestCase {
    private let screen = CGSize(width: 1000, height: 600)

    func testCenteredCursor() {
        let l = ZoomGeometry.layout(cursor: CGPoint(x: 500, y: 300), screenSize: screen, lensSize: 200, factor: 2)
        XCTAssertEqual(l.lensFrame, CGRect(x: 400, y: 200, width: 200, height: 200))
        XCTAssertEqual(l.sourceRect, CGRect(x: 450, y: 250, width: 100, height: 100))
        XCTAssertEqual(l.contentFrame, CGRect(x: -900, y: -500, width: 2000, height: 1200))
    }

    func testCursorStaysAtLensCenterWhenNotClamped() {
        let cursor = CGPoint(x: 321, y: 123)
        let l = ZoomGeometry.layout(cursor: cursor, screenSize: screen, lensSize: 300, factor: 3)
        // Le point de l'écran sous le curseur doit tomber au centre de la loupe.
        let mapped = CGPoint(x: cursor.x * 3 + l.contentFrame.minX, y: cursor.y * 3 + l.contentFrame.minY)
        XCTAssertEqual(mapped.x, 150, accuracy: 1e-9)
        XCTAssertEqual(mapped.y, 150, accuracy: 1e-9)
    }

    func testClampsAtCorners() {
        let bl = ZoomGeometry.layout(cursor: .zero, screenSize: screen, lensSize: 200, factor: 2)
        XCTAssertEqual(bl.lensFrame.origin, .zero)
        XCTAssertEqual(bl.sourceRect.origin, .zero)
        XCTAssertEqual(bl.contentFrame.origin, .zero)
        let tr = ZoomGeometry.layout(cursor: CGPoint(x: 1000, y: 600), screenSize: screen, lensSize: 200, factor: 2)
        XCTAssertEqual(tr.lensFrame, CGRect(x: 800, y: 400, width: 200, height: 200))
        XCTAssertEqual(tr.sourceRect, CGRect(x: 900, y: 500, width: 100, height: 100))
    }

    func testCursorOutsideScreenIsPulledInside() {
        let l = ZoomGeometry.layout(cursor: CGPoint(x: -500, y: 9999), screenSize: screen, lensSize: 200, factor: 2)
        XCTAssertTrue(CGRect(origin: .zero, size: screen).contains(l.sourceRect))
        XCTAssertTrue(CGRect(origin: .zero, size: screen).contains(l.lensFrame))
    }

    func testFactorIsClamped() {
        XCTAssertEqual(ZoomGeometry.clampFactor(0.2), ZoomGeometry.minFactor)
        XCTAssertEqual(ZoomGeometry.clampFactor(99), ZoomGeometry.maxFactor)
        let l = ZoomGeometry.layout(cursor: CGPoint(x: 500, y: 300), screenSize: screen, lensSize: 200, factor: 100)
        XCTAssertEqual(l.sourceRect.width, 200 / ZoomGeometry.maxFactor, accuracy: 1e-9)
    }

    func testLensLargerThanScreenIsReduced() {
        let l = ZoomGeometry.layout(cursor: CGPoint(x: 10, y: 10), screenSize: CGSize(width: 300, height: 200), lensSize: 800, factor: 2)
        XCTAssertEqual(l.lensFrame.width, 200)
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 300, height: 200).contains(l.lensFrame))
        XCTAssertTrue(CGRect(x: 0, y: 0, width: 300, height: 200).contains(l.sourceRect))
    }

    func testSourceAlwaysInsideScreenAndRatioMatchesFactor() {
        let bounds = CGRect(origin: .zero, size: screen)
        for x in stride(from: -50.0, through: 1050.0, by: 70) {
            for y in stride(from: -50.0, through: 650.0, by: 70) {
                for f in [1.5, 2.0, 4.0] {
                    let l = ZoomGeometry.layout(cursor: CGPoint(x: x, y: y), screenSize: screen, lensSize: 320, factor: f)
                    XCTAssertTrue(bounds.contains(l.sourceRect))
                    XCTAssertTrue(bounds.contains(l.lensFrame))
                    XCTAssertEqual(l.lensFrame.width / l.sourceRect.width, f, accuracy: 1e-9)
                }
            }
        }
    }
}
