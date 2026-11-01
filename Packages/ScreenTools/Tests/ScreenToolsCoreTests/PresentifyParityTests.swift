import XCTest
@testable import ScreenToolsCore

final class PresentifyParityTests: XCTestCase {
    // MARK: - Contraintes de forme

    func testShiftSnapsLineToFortyFiveDegrees() {
        let p = ShapeGeometry.constrain(.line, from: .zero, to: CGPoint(x: 100, y: 10))
        XCTAssertEqual(Double(p.y), 0, accuracy: 0.001)
        XCTAssertEqual(Double(p.x), hypot(100, 10), accuracy: 0.001)
        let d = ShapeGeometry.constrain(.arrow, from: .zero, to: CGPoint(x: 50, y: 60))
        XCTAssertEqual(Double(d.x), Double(d.y), accuracy: 0.001)
    }

    func testShiftMakesSquareKeepingDirection() {
        let p = ShapeGeometry.constrain(.rectangle, from: CGPoint(x: 10, y: 10), to: CGPoint(x: -40, y: 30))
        XCTAssertEqual(p, CGPoint(x: -40, y: 60))
        XCTAssertEqual(ShapeGeometry.constrain(.pen, from: .zero, to: CGPoint(x: 3, y: 4)), CGPoint(x: 3, y: 4))
    }

    func testConstrainedExtendOnModel() {
        var m = DrawingModel()
        m.beginStroke(kind: .ellipse, color: .red, width: 4, at: .zero)
        m.extendStroke(to: CGPoint(x: 80, y: 20), constrain: true)
        XCTAssertEqual(m.current?.rect?.width, m.current?.rect?.height)
    }

    // MARK: - Nouveaux outils

    func testLineAndEllipseAreShapes() {
        var m = DrawingModel()
        m.beginStroke(kind: .line, color: .red, width: 4, at: .zero)
        m.extendStroke(to: CGPoint(x: 5, y: 5)); m.extendStroke(to: CGPoint(x: 50, y: 0))
        XCTAssertTrue(m.endStroke())
        XCTAssertEqual(m.strokes[0].points.count, 2)
        XCTAssertTrue(DrawKind.ellipse.isShape)
        XCTAssertFalse(DrawKind.text.isShape)
    }

    func testTextIsAddedUndoableAndEmptyIgnored() {
        var m = DrawingModel()
        XCTAssertFalse(m.addText("   ", at: .zero, color: .red, fontSize: 40))
        XCTAssertTrue(m.addText("Salut", at: CGPoint(x: 10, y: 10), color: .red, fontSize: 40))
        XCTAssertEqual(m.strokes.count, 1)
        m.undo()
        XCTAssertTrue(m.strokes.isEmpty)
        m.redo()
        XCTAssertEqual(m.strokes[0].text, "Salut")
    }

    func testTextAndEraserCannotBeBegunAsStrokes() {
        var m = DrawingModel()
        m.beginStroke(kind: .text, color: .red, width: 4, at: .zero)
        m.beginStroke(kind: .eraser, color: .red, width: 4, at: .zero)
        XCTAssertNil(m.current)
    }

    // MARK: - Gomme

    func testEraserRemovesTopmostHitAndIsUndoable() {
        var m = DrawingModel()
        m.beginStroke(kind: .rectangle, color: .red, width: 4, at: .zero)
        m.extendStroke(to: CGPoint(x: 100, y: 100)); m.endStroke()
        m.beginStroke(kind: .line, color: .blue, width: 4, at: CGPoint(x: 0, y: 50))
        m.extendStroke(to: CGPoint(x: 100, y: 50)); m.endStroke()
        XCTAssertFalse(m.erase(at: CGPoint(x: 50, y: 70)))        // vide à l'intérieur d'un rectangle non rempli
        XCTAssertTrue(m.erase(at: CGPoint(x: 50, y: 52)))          // la ligne
        XCTAssertEqual(m.strokes.count, 1)
        m.undo()
        XCTAssertEqual(m.strokes.count, 2)
        XCTAssertEqual(m.strokes[1].kind, .line)                   // retrouve sa place
        m.redo()
        XCTAssertEqual(m.strokes.count, 1)
    }

    func testEraserHonoursSurfaceAndFill() {
        var m = DrawingModel()
        m.beginStroke(kind: .rectangle, color: .red, width: 2, at: .zero, surface: 7, filled: true)
        m.extendStroke(to: CGPoint(x: 100, y: 100)); m.endStroke()
        XCTAssertFalse(m.erase(at: CGPoint(x: 50, y: 50), surface: 1))
        XCTAssertTrue(m.erase(at: CGPoint(x: 50, y: 50), surface: 7))
    }

    func testHitTestEllipseEdgeAndText() {
        let e = Stroke(kind: .ellipse, color: .red, width: 2, points: [.zero, CGPoint(x: 100, y: 100)])
        XCTAssertTrue(e.hits(CGPoint(x: 100, y: 50), tolerance: 4))
        XCTAssertFalse(e.hits(CGPoint(x: 50, y: 50), tolerance: 4))
        let t = Stroke(kind: .text, color: .red, width: 1, points: [CGPoint(x: 10, y: 10)], text: "abc", fontSize: 20)
        XCTAssertTrue(t.hits(CGPoint(x: 20, y: 20), tolerance: 2))
        XCTAssertFalse(t.hits(CGPoint(x: 200, y: 200), tolerance: 2))
    }

    // MARK: - Couleurs

    func testRandomColorsAreVividAndInRange() {
        var g = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let c = RGBA.random(using: &g)
            for v in [c.r, c.g, c.b] { XCTAssertTrue((0...1).contains(v)) }
            XCTAssertGreaterThanOrEqual(max(c.r, c.g, c.b), 0.8)
            XCTAssertLessThanOrEqual(min(c.r, c.g, c.b), 0.36)
        }
    }

    func testHSBPrimaries() {
        XCTAssertEqual(RGBA.hsb(0, 1, 1), RGBA(1, 0, 0))
        XCTAssertEqual(RGBA.hsb(1.0 / 3, 1, 1), RGBA(0, 1, 0))
    }

    // MARK: - Réglages

    func testSettingsRoundTrip() throws {
        var s = ScreenToolsSettings()
        s.spotlight.shape = .rhombus; s.zoom.shape = .squircle; s.highlight.showOnlyOnClick = true
        s.draw.filled = true; s.draw.favorites[2] = .white; s.draw.autoEraseSeconds = 5
        let back = try JSONDecoder().decode(ScreenToolsSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testLegacySettingsStillDecode() throws {
        let legacy = #"{"spotlight":{"radius":200,"opacity":0.5,"feather":10},"zoom":{"factor":3,"lensSize":400,"circular":false,"framesPerSecond":30},"draw":{"kind":"arrow","color":{"r":1,"g":0,"b":0,"a":1},"lineWidth":8}}"#
        let s = try JSONDecoder().decode(ScreenToolsSettings.self, from: Data(legacy.utf8))
        XCTAssertEqual(s.spotlight.radius, 200)
        XCTAssertEqual(s.spotlight.shape, .circle)
        XCTAssertEqual(s.zoom.shape, .squircle)
        XCTAssertEqual(s.draw.kind, .arrow)
        XCTAssertEqual(s.draw.favorites, RGBA.defaultFavorites)
        XCTAssertTrue(s.toolbarVisible)
    }

    func testClampKeepsFiveFavoritesAndRanges() {
        var s = ScreenToolsSettings()
        s.draw.favorites = [.red]
        s.draw.lineWidth = 500; s.draw.opacity = 0; s.draw.fontSize = 1
        s.highlight.size = 1; s.zoom.wheelStep = 9
        let c = s.clamped()
        XCTAssertEqual(c.draw.favorites.count, 5)
        XCTAssertEqual(c.draw.favorites[0], .red)
        XCTAssertEqual(c.draw.lineWidth, 50)
        XCTAssertEqual(c.draw.opacity, 0.1)
        XCTAssertEqual(c.draw.fontSize, 12)
        XCTAssertEqual(c.highlight.size, 20)
        XCTAssertEqual(c.zoom.wheelStep, 1)
    }

    func testWheelSteppedFactorIsBounded() {
        XCTAssertEqual(ZoomGeometry.steppedFactor(2, clicks: 2, step: 0.25), 2.5)
        XCTAssertEqual(ZoomGeometry.steppedFactor(7.9, clicks: 5, step: 0.25), ZoomGeometry.maxFactor)
        XCTAssertEqual(ZoomGeometry.steppedFactor(1.3, clicks: -5, step: 0.25), ZoomGeometry.minFactor)
    }

    func testDefaultHotkeysCoverHighlightWithoutConflict() {
        let h = HotkeyConfig.default
        XCTAssertNotNil(h.bindings[.toggleHighlight])
        XCTAssertTrue(h.conflicts().isEmpty)
        XCTAssertTrue(h.invalidActions().isEmpty)
    }
}
