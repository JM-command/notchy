import Foundation

/// Réglages de l'animation du chat.
public struct CatConfig: Equatable {
    /// Cadence de la course à charge nulle / pleine charge (images par seconde).
    public var minRunFPS: Double = 4
    public var maxRunFPS: Double = 24
    /// Cadence de la respiration au repos.
    public var restFPS: Double = 1.2
    /// Seuils (avec hysteresis) de passage repos <-> course sur la charge lissée.
    public var restEnter: Double = 0.04
    public var restExit: Double = 0.08
    /// Constantes de temps du lissage : montée rapide, descente lente (secondes).
    public var attackTau: Double = 0.8
    public var releaseTau: Double = 2.0
    /// Période d'échantillonnage du CPU.
    public var sampleInterval: TimeInterval = 1.0

    public static let `default` = CatConfig()
    public init() {}
}

public enum CatSpeed {
    /// Charge (0...1) vers cadence de course. Continue, strictement croissante, courbe en
    /// ease-out pour que les petites charges se voient déjà.
    public static func framesPerSecond(load: Double, config: CatConfig = .default) -> Double {
        let l = min(1, max(0, load))
        let eased = 1 - (1 - l) * (1 - l)
        return config.minRunFPS + (config.maxRunFPS - config.minRunFPS) * eased
    }
}

/// Lissage exponentiel dépendant du temps : insensible à la cadence d'appel,
/// monte vite (attack) et redescend lentement (release).
public struct LoadSmoother {
    public private(set) var value: Double
    private let attackTau: Double
    private let releaseTau: Double

    public init(initial: Double = 0, attackTau: Double, releaseTau: Double) {
        self.value = initial
        self.attackTau = attackTau
        self.releaseTau = releaseTau
    }

    @discardableResult
    public mutating func step(target: Double, dt: TimeInterval) -> Double {
        guard dt > 0 else { return value }
        let tau = target > value ? attackTau : releaseTau
        let alpha = 1 - exp(-dt / max(tau, 0.0001))
        value += (min(1, max(0, target)) - value) * alpha
        return value
    }
}
