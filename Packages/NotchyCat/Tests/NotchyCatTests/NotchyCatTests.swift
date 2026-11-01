import XCTest
@testable import NotchyCat

final class LoadSmootherTests: XCTestCase {
    func testConvergesToTarget() {
        var s = LoadSmoother(attackTau: 0.8, releaseTau: 2)
        for _ in 0..<200 { s.step(target: 0.7, dt: 0.1) }
        XCTAssertEqual(s.value, 0.7, accuracy: 0.001)
    }

    func testNoOvershootAndMonotone() {
        var s = LoadSmoother(attackTau: 0.8, releaseTau: 2)
        var last = s.value
        for _ in 0..<100 {
            let v = s.step(target: 1, dt: 0.25)
            XCTAssertGreaterThanOrEqual(v, last)
            XCTAssertLessThanOrEqual(v, 1)
            last = v
        }
    }

    func testAttackFasterThanRelease() {
        var up = LoadSmoother(initial: 0, attackTau: 0.8, releaseTau: 2)
        var down = LoadSmoother(initial: 1, attackTau: 0.8, releaseTau: 2)
        up.step(target: 1, dt: 1)
        down.step(target: 0, dt: 1)
        XCTAssertGreaterThan(up.value, 1 - down.value)
    }

    func testIndependentOfStepSize() {
        var a = LoadSmoother(attackTau: 0.8, releaseTau: 2)
        var b = LoadSmoother(attackTau: 0.8, releaseTau: 2)
        a.step(target: 1, dt: 1)
        for _ in 0..<10 { b.step(target: 1, dt: 0.1) }
        XCTAssertEqual(a.value, b.value, accuracy: 1e-9)
    }

    func testZeroDtLeavesValueUntouched() {
        var s = LoadSmoother(initial: 0.3, attackTau: 0.8, releaseTau: 2)
        XCTAssertEqual(s.step(target: 1, dt: 0), 0.3)
    }

    func testOscillatingLoadStaysSmooth() {
        // Charge brute qui saute entre 0.2 et 0.8 chaque seconde : la sortie ne doit pas suivre.
        var s = LoadSmoother(initial: 0.5, attackTau: 0.8, releaseTau: 2)
        var values: [Double] = []
        for i in 0..<60 { values.append(s.step(target: i % 2 == 0 ? 0.8 : 0.2, dt: 1)) }
        let tail = values.suffix(20)
        XCTAssertLessThan(tail.max()! - tail.min()!, 0.35)
    }
}

final class CatSpeedTests: XCTestCase {
    func testBounds() {
        let c = CatConfig.default
        XCTAssertEqual(CatSpeed.framesPerSecond(load: 0, config: c), c.minRunFPS, accuracy: 1e-9)
        XCTAssertEqual(CatSpeed.framesPerSecond(load: 1, config: c), c.maxRunFPS, accuracy: 1e-9)
        XCTAssertEqual(CatSpeed.framesPerSecond(load: -5), c.minRunFPS, accuracy: 1e-9)
        XCTAssertEqual(CatSpeed.framesPerSecond(load: 9), c.maxRunFPS, accuracy: 1e-9)
    }

    func testStrictlyIncreasingAndContinuous() {
        var last = CatSpeed.framesPerSecond(load: 0)
        var maxJump = 0.0
        for i in 1...1000 {
            let v = CatSpeed.framesPerSecond(load: Double(i) / 1000)
            XCTAssertGreaterThan(v, last)
            maxJump = max(maxJump, v - last)
            last = v
        }
        XCTAssertLessThan(maxJump, 0.05)
    }

    func testHysteresisGap() {
        let c = CatConfig.default
        XCTAssertLessThan(c.restEnter, c.restExit)
    }
}

final class CPUTicksTests: XCTestCase {
    func testLoadFromDelta() {
        let a = CPUTicks(busy: 100, idle: 900)
        let b = CPUTicks(busy: 150, idle: 950)
        XCTAssertEqual(CPUTicks.load(from: a, to: b)!, 0.5, accuracy: 1e-9)
    }

    func testNoElapsedTicksOrCounterReset() {
        let a = CPUTicks(busy: 100, idle: 900)
        XCTAssertNil(CPUTicks.load(from: a, to: a))
        XCTAssertNil(CPUTicks.load(from: a, to: CPUTicks(busy: 10, idle: 10)))
    }

    func testRealSamplerReturnsValidLoad() {
        let s = CPUSampler()
        XCTAssertNil(s.sample())
        var spin = 0.0
        let end = Date().addingTimeInterval(0.3)
        while Date() < end { spin += sin(spin) + 1 }
        let load = s.sample()
        XCTAssertNotNil(load)
        XCTAssertTrue((0...1).contains(load ?? -1))
    }
}

final class CatSpritesTests: XCTestCase {
    func testFrameCountsAndSize() {
        XCTAssertEqual(CatSprites.run.count, 8)
        XCTAssertEqual(CatSprites.rest.count, 2)
        XCTAssertEqual(CatSprites.run[0].width, CatSprites.gridWidth * CatSprites.scale)
    }

    func testRunFramesAreDistinctAndNonEmpty() {
        let grids = (0..<CatSprites.runFrameCount).map { CatSprites.runGrid($0).cells }
        XCTAssertEqual(Set(grids).count, grids.count)
        for g in grids { XCTAssertTrue(g.contains(true)) }
    }
}

@MainActor
final class CatAnimatorTests: XCTestCase {
    func testRestsWhenIdleAndRunsUnderLoad() {
        let a = CatAnimator()
        for _ in 0..<5 { a.advance(dt: 1) }
        XCTAssertEqual(a.frame.kind, .rest)
        a.ingest(load: 0.9)
        for _ in 0..<5 { a.advance(dt: 0.25) }
        XCTAssertEqual(a.frame.kind, .run)
        XCTAssertGreaterThan(a.framesPerSecond, a.config.minRunFPS)
    }

    func testHysteresisPreventsFlapping() {
        let a = CatAnimator()
        a.ingest(load: 0.9)
        for _ in 0..<20 { a.advance(dt: 0.25) }
        a.ingest(load: 0.06) // entre restEnter et restExit
        for _ in 0..<2 { a.advance(dt: 0.25) }
        XCTAssertEqual(a.frame.kind, .run)
    }

    func testPauseStopsTimers() {
        let a = CatAnimator()
        a.start()
        XCTAssertTrue(a.isActive)
        a.setRecording(true)
        XCTAssertFalse(a.isActive)
        a.setRecording(false); a.setVisible(false)
        XCTAssertFalse(a.isActive)
        a.setVisible(true)
        XCTAssertTrue(a.isActive)
        a.stop()
        XCTAssertFalse(a.isActive)
    }
}
