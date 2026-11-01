import XCTest
@testable import RecorderCore

final class RecorderCoreTests: XCTestCase {
    func testHappyPath() {
        var s = RecorderState.idle
        for e in [RecorderEvent.start, .started, .pause, .resume, .stop] {
            s = RecorderTransition.next(from: s, on: e)!
        }
        XCTAssertEqual(s, .finishing)
        let url = URL(fileURLWithPath: "/tmp/a.mp4")
        s = RecorderTransition.next(from: s, on: .finished(url))!
        XCTAssertEqual(s, .finished(url))
        XCTAssertEqual(RecorderTransition.next(from: s, on: .dismiss), .idle)
    }

    func testRefusedTransitions() {
        XCTAssertNil(RecorderTransition.next(from: .idle, on: .pause))
        XCTAssertNil(RecorderTransition.next(from: .recording, on: .start))
        XCTAssertNil(RecorderTransition.next(from: .paused, on: .pause))
        XCTAssertNil(RecorderTransition.next(from: .finishing, on: .resume))
    }

    func testFailureAndRestart() {
        let s = RecorderTransition.next(from: .recording, on: .failed("x"))
        XCTAssertEqual(s, .failed("x"))
        XCTAssertEqual(RecorderTransition.next(from: s!, on: .start), .preparing)
        XCTAssertEqual(RecorderTransition.next(from: .preparing, on: .stop), .idle)
    }

    func testIsActiveAndTimer() {
        XCTAssertTrue(RecorderState.recording.isActive)
        XCTAssertFalse(RecorderState.idle.isActive)
        XCTAssertTrue(RecorderState.paused.showsTimer)
        XCTAssertFalse(RecorderState.finishing.showsTimer)
    }

    func testClockExcludesPauses() {
        var c = RecordingClock()
        let t0 = Date(timeIntervalSince1970: 1000)
        c.start(at: t0)
        c.pause(at: t0.addingTimeInterval(10))
        XCTAssertEqual(c.elapsed(at: t0.addingTimeInterval(50)), 10, accuracy: 0.001)
        c.resume(at: t0.addingTimeInterval(60))
        XCTAssertEqual(c.elapsed(at: t0.addingTimeInterval(65)), 15, accuracy: 0.001)
        c.reset()
        XCTAssertEqual(c.elapsed(at: t0), 0)
        XCTAssertFalse(c.isRunning)
    }

    func testClockFormat() {
        XCTAssertEqual(RecordingClock.format(0), "00:00")
        XCTAssertEqual(RecordingClock.format(187.9), "03:07")
        XCTAssertEqual(RecordingClock.format(3729), "1:02:09")
        XCTAssertEqual(RecordingClock.format(-5), "00:00")
    }

    func testFileName() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let d = Date(timeIntervalSince1970: 1_793_543_405) // 2026-11-01 14:30:05 UTC
        XCTAssertEqual(RecorderOutput.fileName(for: d, calendar: cal), "Notchy 2026-11-01 à 14.30.05.mp4")
    }

    func testUniqueURL() {
        let folder = URL(fileURLWithPath: "/x")
        var taken: Set<String> = ["/x/a.mp4", "/x/a 2.mp4"]
        let u = RecorderOutput.uniqueURL(in: folder, name: "a.mp4") { taken.contains($0.path) }
        XCTAssertEqual(u.lastPathComponent, "a 3.mp4")
        taken = []
        XCTAssertEqual(RecorderOutput.uniqueURL(in: folder, name: "a.mp4") { taken.contains($0.path) }.lastPathComponent, "a.mp4")
    }

    func testOutputFolder() {
        let home = URL(fileURLWithPath: "/Users/t")
        XCTAssertEqual(RecorderOutput.folder(custom: nil, home: home).path, "/Users/t/Movies/Notchy")
        XCTAssertEqual(RecorderOutput.folder(custom: "  ", home: home).path, "/Users/t/Movies/Notchy")
        XCTAssertEqual(RecorderOutput.folder(custom: "/Volumes/Z", home: home).path, "/Volumes/Z")
    }

    func testSettingsCodableAndSizes() throws {
        var s = RecorderSettings()
        s.bubbleSize = .large
        s.microphoneEnabled = true
        let back = try JSONDecoder().decode(RecorderSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        XCTAssertLessThan(BubbleSize.small.diameter, BubbleSize.medium.diameter)
        XCTAssertLessThan(BubbleSize.medium.diameter, BubbleSize.large.diameter)
    }

    func testGifPlanFrames() {
        let p = GifPlan(duration: 4, sourceWidth: 3024, sourceHeight: 1964, fps: .ten, maxWidth: .w720)
        XCTAssertEqual(p.delay, 0.1, accuracy: 0.0001)
        XCTAssertEqual(p.frameCount, 40)
        XCTAssertEqual(p.times.first, 0)
        XCTAssertLessThan(p.times.last!, 4)
        // 15 i/s : délai arrondi à 0,07 s (14,3 i/s)
        let q = GifPlan(duration: 2, sourceWidth: 1000, sourceHeight: 500, fps: .fifteen, maxWidth: .w480)
        XCTAssertEqual(q.delay, 0.07, accuracy: 0.0001)
        XCTAssertEqual(q.frameCount, 28)
    }

    func testGifPlanCapsFrames() {
        let p = GifPlan(duration: 600, sourceWidth: 1920, sourceHeight: 1080, fps: .twenty, maxWidth: .w960)
        XCTAssertLessThanOrEqual(p.frameCount, GifPlan.maxFrames)
        XCTAssertGreaterThan(p.delay, 0.05)
    }

    func testGifPlanShortAndEmpty() {
        XCTAssertEqual(GifPlan(duration: 0, sourceWidth: 100, sourceHeight: 100, fps: .ten, maxWidth: .w480).frameCount, 1)
        XCTAssertEqual(GifPlan(duration: 0.03, sourceWidth: 100, sourceHeight: 100, fps: .ten, maxWidth: .w480).frameCount, 1)
    }

    func testGifDimensions() {
        let a = GifPlan.dimensions(sourceWidth: 3024, sourceHeight: 1964, maxWidth: 720)
        XCTAssertEqual(a.0, 720)
        XCTAssertEqual(a.1, 468)
        // pas d'agrandissement
        let b = GifPlan.dimensions(sourceWidth: 300, sourceHeight: 201, maxWidth: 720)
        XCTAssertEqual(b.0, 300)
        XCTAssertEqual(b.1 % 2, 0)
        XCTAssertEqual(GifPlan.dimensions(sourceWidth: 0, sourceHeight: 0, maxWidth: 480).0, 2)
    }

    func testGifNameAndProgress() {
        XCTAssertEqual(GifPlan.gifName(forVideoNamed: "Notchy 2026-11-01 à 14.30.05.mp4"), "Notchy 2026-11-01 à 14.30.05.gif")
        XCTAssertEqual(GifPlan.progress(done: 5, total: 10), 0.5)
        XCTAssertEqual(GifPlan.progress(done: 5, total: 0), 0)
        XCTAssertEqual(GifPlan.progress(done: 20, total: 10), 1)
    }

    func testSettingsDecodeOldJSON() throws {
        let old = #"{"cameraEnabled":false,"bubbleSize":"large","mirror":true,"bubbleInVideo":true,"microphoneEnabled":true}"#
        let s = try JSONDecoder().decode(RecorderSettings.self, from: Data(old.utf8))
        XCTAssertFalse(s.cameraEnabled)
        XCTAssertEqual(s.bubbleSize, .large)
        XCTAssertEqual(s.gifFPS, .fifteen)
        XCTAssertEqual(s.gifWidth, .w720)
    }

    func testScreenPermissionError() {
        let d = RecorderErrorText.screenCaptureDomain
        XCTAssertTrue(RecorderErrorText.isScreenPermission(domain: d, code: -3801))
        XCTAssertFalse(RecorderErrorText.isScreenPermission(domain: d, code: -3802))
        XCTAssertFalse(RecorderErrorText.isScreenPermission(domain: "NSCocoaErrorDomain", code: -3801))
        XCTAssertEqual(RecorderErrorText.message(domain: d, code: -3801, fallback: "x"), RecorderErrorText.permissionGuide)
        XCTAssertTrue(RecorderErrorText.message(domain: d, code: -3802, fallback: "x").contains("démarrer"))
        XCTAssertEqual(RecorderErrorText.message(domain: d, code: -1, fallback: "brut"), "brut")
        XCTAssertEqual(RecorderErrorText.message(domain: "Autre", code: -3801, fallback: "brut"), "brut")
    }
}
