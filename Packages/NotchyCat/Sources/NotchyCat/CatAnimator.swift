import CoreGraphics
import Foundation

public struct CatFrame: Equatable {
    public enum Kind { case run, rest }
    public var kind: Kind
    public var index: Int

    public var image: CGImage {
        switch kind {
        case .run: CatSprites.run[index % CatSprites.runFrameCount]
        case .rest: CatSprites.rest[index % CatSprites.restFrameCount]
        }
    }
}

/// Pilote l'animation : échantillonne le CPU à 1 Hz, lisse la charge, fait avancer les frames
/// à une cadence qui en dépend. Aucun timer ne tourne quand c'est en pause.
@MainActor
public final class CatAnimator: ObservableObject {
    @Published public private(set) var frame = CatFrame(kind: .rest, index: 0)

    public let config: CatConfig
    public private(set) var smoothedLoad: Double = 0
    public private(set) var framesPerSecond: Double = 0

    private let sampler: CPUSampler
    private var smoother: LoadSmoother
    private var rawLoad: Double = 0
    private var isResting = true
    private var started = false
    private var visible = true
    private var recording = false
    private var lastTick: Date?
    private var frameTimer: Timer?
    private var sampleTimer: Timer?

    public var isActive: Bool { started && visible && !recording }

    public init(config: CatConfig = .default, sampler: CPUSampler = CPUSampler()) {
        self.config = config
        self.sampler = sampler
        self.smoother = LoadSmoother(attackTau: config.attackTau, releaseTau: config.releaseTau)
    }

    public func start() {
        started = true
        refreshTimers()
    }

    public func stop() {
        started = false
        refreshTimers()
    }

    /// Notch cachée / visible.
    public func setVisible(_ visible: Bool) {
        self.visible = visible
        refreshTimers()
    }

    /// Mode enregistrement : le chat se fige pour ne rien coûter ni apparaître.
    public func setRecording(_ recording: Bool) {
        self.recording = recording
        refreshTimers()
    }

    /// Injecte une charge brute (le sampler le fait chaque seconde ; utile aussi pour la démo et les tests).
    public func ingest(load: Double) {
        rawLoad = min(1, max(0, load))
    }

    /// Avance le lissage de `dt` secondes et met à jour mode, cadence et frame.
    func advance(dt: TimeInterval) {
        smoothedLoad = smoother.step(target: rawLoad, dt: dt)
        if isResting, smoothedLoad > config.restExit { isResting = false; setFrame(.run, 0) }
        else if !isResting, smoothedLoad < config.restEnter { isResting = true; setFrame(.rest, 0) }

        if isResting {
            framesPerSecond = config.restFPS
            setFrame(.rest, (frame.index + 1) % CatSprites.restFrameCount)
        } else {
            framesPerSecond = CatSpeed.framesPerSecond(load: smoothedLoad, config: config)
            setFrame(.run, (frame.index + 1) % CatSprites.runFrameCount)
        }
    }

    private func setFrame(_ kind: CatFrame.Kind, _ index: Int) {
        let new = CatFrame(kind: kind, index: index)
        if new != frame { frame = new }
    }

    // MARK: Timers

    private func refreshTimers() {
        if isActive {
            guard frameTimer == nil else { return }
            sampler.reset()
            lastTick = Date()
            scheduleSampleTimer()
            scheduleNextFrame()
        } else {
            frameTimer?.invalidate(); frameTimer = nil
            sampleTimer?.invalidate(); sampleTimer = nil
            lastTick = nil
        }
    }

    private func scheduleSampleTimer() {
        let timer = Timer(timeInterval: config.sampleInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if let load = self?.sampler.sample() { self?.ingest(load: load) }
            }
        }
        timer.tolerance = config.sampleInterval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        sampleTimer = timer
    }

    private func scheduleNextFrame() {
        let fps = framesPerSecond > 0 ? framesPerSecond : config.restFPS
        let timer = Timer(timeInterval: 1 / fps, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = (1 / fps) * 0.1
        RunLoop.main.add(timer, forMode: .common)
        frameTimer = timer
    }

    private func tick() {
        let now = Date()
        let dt = now.timeIntervalSince(lastTick ?? now)
        lastTick = now
        advance(dt: dt)
        guard isActive else { return }
        scheduleNextFrame()
    }
}
