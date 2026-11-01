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
    private func alpha(_ image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 3, to: data.count, by: 4).map { data[$0] }
    }

    func testFrameCountsAndSize() {
        XCTAssertEqual(CatSprites.run.count, 10)
        XCTAssertEqual(CatSprites.rest.count, 8)
        for f in CatSprites.run + CatSprites.rest {
            XCTAssertEqual(f.width, CatSprites.gridWidth * CatSprites.scale)
            XCTAssertEqual(f.height, CatSprites.gridHeight * CatSprites.scale)
        }
    }

    func testFramesAreDistinctAndNonEmpty() {
        let frames = (CatSprites.run + CatSprites.rest).map(alpha)
        XCTAssertEqual(Set(frames).count, frames.count)
        for f in frames { XCTAssertTrue(f.contains { $0 > 200 }) }
    }

    func testCatIsNeverCropped() {
        // Aucun pixel opaque sur le pourtour : la silhouette tient entièrement dans la zone.
        for f in CatSprites.run + CatSprites.rest {
            let a = alpha(f), w = f.width, h = f.height
            for x in 0..<w {
                XCTAssertEqual(a[x], 0); XCTAssertEqual(a[(h - 1) * w + x], 0)
            }
            for y in 0..<h {
                XCTAssertEqual(a[y * w], 0); XCTAssertEqual(a[y * w + w - 1], 0)
            }
        }
    }

    func testRunCycleLoopsSmoothly() {
        // La dernière image doit être plus proche de la première que de n'importe quelle autre image de mi-cycle.
        func diff(_ a: [UInt8], _ b: [UInt8]) -> Int { zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } }
        let r = CatSprites.run.map(alpha)
        let wrap = diff(r[r.count - 1], r[0])
        XCTAssertLessThan(wrap, diff(r[0], r[r.count / 2]))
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

final class SystemMonitorTests: XCTestCase {
    func testPressureLevels() {
        XCTAssertEqual(MemoryPressure(level: 1), .normal)
        XCTAssertEqual(MemoryPressure(level: 2), .warning)
        XCTAssertEqual(MemoryPressure(level: 4), .critical)
        XCTAssertEqual(MemoryPressure(level: 0), .normal)
    }

    func testTopSortsByCPUThenMemory() {
        let s = [ProcessStat(pid: 1, name: "a", cpu: 5, memoryBytes: 10),
                 ProcessStat(pid: 2, name: "b", cpu: 50, memoryBytes: 1),
                 ProcessStat(pid: 3, name: "c", cpu: 5, memoryBytes: 99)]
        XCTAssertEqual(SystemMonitor.top(s, limit: 2).map(\.pid), [2, 3])
    }

    func testLiveSampleIsCoherent() {
        let m = SystemMonitor()
        XCTAssertNil(m.sample())
        var spin = 0.0
        let end = Date().addingTimeInterval(0.3)
        while Date() < end { spin += sin(spin) + 1 }
        guard let s = m.sample() else { return XCTFail("pas de relevé") }
        XCTAssertGreaterThan(s.coreLoads.count, 0)
        XCTAssertTrue((0...1).contains(s.totalLoad))
        XCTAssertTrue(s.coreLoads.allSatisfy { (0...1).contains($0) })
        XCTAssertGreaterThan(s.memoryTotal, 0)
        XCTAssertLessThanOrEqual(s.memoryUsed, s.memoryTotal)
        XCTAssertFalse(s.processes.isEmpty)
        XCTAssertEqual(s.processes, s.processes.sorted { $0.cpu > $1.cpu })
        XCTAssertTrue(s.processes.allSatisfy { !$0.name.isEmpty })
    }

    @MainActor func testModelReadsNothingUntilStarted() {
        let model = SystemMonitorModel()
        XCTAssertFalse(model.isRunning)
        XCTAssertNil(model.snapshot)
        model.start(); XCTAssertTrue(model.isRunning)
        model.stop(); XCTAssertFalse(model.isRunning)
    }
}
