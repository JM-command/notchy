import XCTest
@testable import ScreenToolsCore

final class DrawingModelTests: XCTestCase {
    private func draw(_ m: inout DrawingModel, _ kind: DrawKind, _ pts: [CGPoint]) {
        m.beginStroke(kind: kind, color: .red, width: 4, at: pts[0])
        pts.dropFirst().forEach { m.extendStroke(to: $0) }
        m.endStroke()
    }

    func testPenAccumulatesPointsAndSkipsTinyMoves() {
        var m = DrawingModel()
        m.beginStroke(kind: .pen, color: .red, width: 4, at: CGPoint(x: 0, y: 0))
        m.extendStroke(to: CGPoint(x: 0.1, y: 0.1))   // trop proche
        m.extendStroke(to: CGPoint(x: 10, y: 0))
        XCTAssertEqual(m.current?.points.count, 2)
        XCTAssertTrue(m.endStroke())
        XCTAssertEqual(m.strokes.count, 1)
        XCTAssertNil(m.current)
    }

    func testSingleClickPenKeepsADot() {
        var m = DrawingModel()
        draw(&m, .pen, [CGPoint(x: 5, y: 5)])
        XCTAssertEqual(m.strokes.count, 1)
    }

    func testShapeKeepsOnlyStartAndEnd() {
        var m = DrawingModel()
        draw(&m, .rectangle, [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 50, y: 30)])
        XCTAssertEqual(m.strokes[0].points, [CGPoint(x: 0, y: 0), CGPoint(x: 50, y: 30)])
    }

    func testTinyShapeIsDiscarded() {
        var m = DrawingModel()
        m.beginStroke(kind: .arrow, color: .red, width: 4, at: .zero)
        m.extendStroke(to: CGPoint(x: 1, y: 1))
        XCTAssertFalse(m.endStroke())
        XCTAssertTrue(m.strokes.isEmpty)
        XCTAssertFalse(m.canUndo)
    }

    func testUndoRedo() {
        var m = DrawingModel()
        draw(&m, .pen, [.zero, CGPoint(x: 10, y: 0)])
        draw(&m, .arrow, [.zero, CGPoint(x: 30, y: 0)])
        XCTAssertTrue(m.undo())
        XCTAssertEqual(m.strokes.map(\.kind), [.pen])
        XCTAssertTrue(m.undo())
        XCTAssertTrue(m.strokes.isEmpty)
        XCTAssertFalse(m.undo())
        XCTAssertTrue(m.redo())
        XCTAssertTrue(m.redo())
        XCTAssertEqual(m.strokes.map(\.kind), [.pen, .arrow])
        XCTAssertFalse(m.redo())
    }

    func testNewStrokeClearsRedo() {
        var m = DrawingModel()
        draw(&m, .pen, [.zero, CGPoint(x: 10, y: 0)])
        m.undo()
        XCTAssertTrue(m.canRedo)
        draw(&m, .pen, [.zero, CGPoint(x: 0, y: 10)])
        XCTAssertFalse(m.canRedo)
    }

    func testClearIsUndoable() {
        var m = DrawingModel()
        draw(&m, .pen, [.zero, CGPoint(x: 10, y: 0)])
        draw(&m, .highlighter, [.zero, CGPoint(x: 20, y: 0)])
        XCTAssertTrue(m.clear())
        XCTAssertTrue(m.strokes.isEmpty)
        XCTAssertTrue(m.undo())
        XCTAssertEqual(m.strokes.count, 2)
        XCTAssertTrue(m.redo())      // rejoue l'effacement
        XCTAssertTrue(m.strokes.isEmpty)
    }

    func testClearOnEmptyIsNoop() {
        var m = DrawingModel()
        XCTAssertFalse(m.clear())
        XCTAssertFalse(m.canUndo)
    }

    func testUndoAfterClearThenNewStrokeOrdering() {
        var m = DrawingModel()
        draw(&m, .pen, [.zero, CGPoint(x: 10, y: 0)])
        m.clear()
        draw(&m, .arrow, [.zero, CGPoint(x: 30, y: 0)])
        m.undo()                      // retire la flèche
        XCTAssertTrue(m.strokes.isEmpty)
        m.undo()                      // annule l'effacement
        XCTAssertEqual(m.strokes.map(\.kind), [.pen])
    }

    func testCancelStrokeLeavesHistoryUntouched() {
        var m = DrawingModel()
        m.beginStroke(kind: .pen, color: .red, width: 4, at: .zero)
        m.cancelStroke()
        XCTAssertNil(m.current)
        XCTAssertFalse(m.canUndo)
    }

    func testHighlighterStyle() {
        let s = Stroke(kind: .highlighter, color: .yellow, width: 4, points: [.zero])
        XCTAssertEqual(s.drawnWidth, 16)
        XCTAssertEqual(s.drawnAlpha, Stroke.highlighterAlpha)
        let p = Stroke(kind: .pen, color: .red, width: 4, points: [.zero])
        XCTAssertEqual(p.drawnWidth, 4)
        XCTAssertEqual(p.drawnAlpha, 1)
    }

    func testRectIsNormalized() {
        let s = Stroke(kind: .rectangle, color: .red, width: 2, points: [CGPoint(x: 50, y: 40), CGPoint(x: 10, y: 10)])
        XCTAssertEqual(s.rect, CGRect(x: 10, y: 10, width: 40, height: 30))
    }

    func testArrowHeadIsSymmetricAndBehindTip() {
        let (a, b) = Stroke.arrowHead(from: .zero, to: CGPoint(x: 100, y: 0), width: 4)
        XCTAssertEqual(a.x, b.x, accuracy: 1e-9)
        XCTAssertEqual(a.y, -b.y, accuracy: 1e-9)
        XCTAssertLessThan(a.x, 100)
        XCTAssertGreaterThan(a.x, 80)
    }
}
