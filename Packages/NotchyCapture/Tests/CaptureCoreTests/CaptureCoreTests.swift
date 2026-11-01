import XCTest
@testable import CaptureCore

final class CaptureCoreTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func testFileName() {
        let date = Date(timeIntervalSince1970: 1_793_543_525) // 2026-11-01 14:32:05 UTC
        XCTAssertEqual(CaptureNaming.fileName(date: date, format: .png, calendar: calendar),
                       "Notchy 2026-11-01 à 14.32.05.png")
        XCTAssertEqual(CaptureNaming.fileName(date: date, format: .jpeg, calendar: calendar),
                       "Notchy 2026-11-01 à 14.32.05.jpg")
        XCTAssertFalse(CaptureNaming.fileName(date: date, format: .png, calendar: calendar).contains(":"))
    }

    func testUniqueName() {
        XCTAssertEqual(CaptureNaming.unique("a.png", existing: []), "a.png")
        XCTAssertEqual(CaptureNaming.unique("a.png", existing: ["A.PNG"]), "a 2.png")
        XCTAssertEqual(CaptureNaming.unique("a.png", existing: ["a.png", "a 2.png"]), "a 3.png")
    }

    func testDefaultFolder() {
        let home = URL(fileURLWithPath: "/Users/x", isDirectory: true)
        XCTAssertEqual(CaptureSettings().outputFolder(home: home).path, "/Users/x/Pictures/Notchy")
    }

    func testCustomFolderAndBlankFallback() {
        let home = URL(fileURLWithPath: "/Users/x", isDirectory: true)
        XCTAssertEqual(CaptureSettings(customFolderPath: "/tmp/caps").outputFolder(home: home).path, "/tmp/caps")
        XCTAssertEqual(CaptureSettings(customFolderPath: "   ").outputFolder(home: home).path, "/Users/x/Pictures/Notchy")
        XCTAssertTrue(CaptureSettings(customFolderPath: "~/Shots").outputFolder(home: home).path.hasSuffix("/Shots"))
    }

    func testClampedQuality() {
        XCTAssertEqual(CaptureSettings(jpegQuality: 7).clamped().jpegQuality, 1)
        XCTAssertEqual(CaptureSettings(jpegQuality: 0).clamped().jpegQuality, 0.5)
        XCTAssertEqual(CaptureSettings(jpegQuality: .nan).clamped().jpegQuality, 0.9)
    }

    func testSettingsRoundTrip() throws {
        let s = CaptureSettings(format: .jpeg, customFolderPath: "/a", jpegQuality: 0.7)
        XCTAssertEqual(try JSONDecoder().decode(CaptureSettings.self, from: JSONEncoder().encode(s)), s)
    }

    func testSelectionRectAnyDirectionAndClamp() {
        let bounds = CGSize(width: 100, height: 50)
        XCTAssertEqual(SelectionGeometry.rect(from: CGPoint(x: 40, y: 30), to: CGPoint(x: 10, y: 5), within: bounds),
                       CGRect(x: 10, y: 5, width: 30, height: 25))
        XCTAssertEqual(SelectionGeometry.rect(from: CGPoint(x: -20, y: -5), to: CGPoint(x: 500, y: 90), within: bounds),
                       CGRect(x: 0, y: 0, width: 100, height: 50))
    }

    func testUsableAndDisplayRect() {
        XCTAssertFalse(SelectionGeometry.isUsable(CGRect(x: 0, y: 0, width: 3, height: 40)))
        XCTAssertTrue(SelectionGeometry.isUsable(CGRect(x: 0, y: 0, width: 4, height: 4)))
        XCTAssertEqual(SelectionGeometry.displayRect(fromViewRect: CGRect(x: 10, y: 20, width: 30, height: 40), screenHeight: 100),
                       CGRect(x: 10, y: 40, width: 30, height: 40))
    }

    func testPixelSize() {
        let s = SelectionGeometry.pixelSize(for: CGRect(x: 0, y: 0, width: 10.4, height: 0.1), scale: 2)
        XCTAssertEqual(s.width, 21)
        XCTAssertEqual(s.height, 1)
    }

    func testTimeoutFires() async {
        do {
            _ = try await CaptureTimeout.run(seconds: 0.1) { () async -> Int in
                // Travail qui ignore l'annulation.
                let end = Date().addingTimeInterval(1)
                while Date() < end { try? await Task.sleep(nanoseconds: 50_000_000) }
                return 1
            }
            XCTFail("aurait dû expirer")
        } catch {
            XCTAssertEqual(error as? CaptureTimeoutError, .timedOut)
        }
    }

    func testTimeoutReturnsResult() async throws {
        let v = try await CaptureTimeout.run(seconds: 2) { 42 }
        XCTAssertEqual(v, 42)
    }

    func testOCRText() {
        XCTAssertEqual(OCRText.join(["  Bonjour ", "", "monde\n"]), "Bonjour\nmonde")
        XCTAssertEqual(OCRText.preview("a\nb", limit: 10), "a b")
        XCTAssertEqual(OCRText.preview(String(repeating: "x", count: 20), limit: 5), "xxxxx…")
    }
}
