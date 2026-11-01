//
//  QuotaPace.swift
//  Notchy
//
//  Calculs purs sur une fenêtre de quota : rythme (attendu vs réel) et heure de vide prévue.
//  Aucune dépendance UI, testé par Scripts/test-quota-pace.sh.
//

import Foundation

/// Une fenêtre de quota (5 h, hebdo) figée à l'instant de lecture. La fin est absolue, donc
/// le temps écoulé reste juste même si la lecture date de quelques minutes.
struct QuotaSnapshot: Equatable, Sendable {
    let label: String
    let usedPercent: Double
    let windowMinutes: Double
    let resetAt: Date

    func minutesUntilReset(at now: Date) -> Double {
        min(max(resetAt.timeIntervalSince(now) / 60, 0), windowMinutes)
    }

    func elapsedPercent(at now: Date) -> Double {
        guard windowMinutes > 0 else { return 0 }
        return (1 - minutesUntilReset(at: now) / windowMinutes) * 100
    }
}

enum QuotaPace: Equatable {
    case ahead   // usage réel inférieur à l'attendu
    case behind  // usage réel supérieur à l'attendu

    static func of(used: Double, expected: Double) -> QuotaPace {
        used > expected ? .behind : .ahead
    }
}

enum QuotaProjection: Equatable {
    case alreadyFull
    case holdsUntilReset
    case emptyAt(Date)
    /// Fenêtre à peine commencée avec de l'usage : pas de projection fiable.
    case insufficientData
}

enum QuotaProjector {
    /// Projection linéaire de l'usage actuel jusqu'à 100 %. `.emptyAt` seulement si le vide
    /// survient avant le reset.
    static func project(_ snapshot: QuotaSnapshot, at now: Date) -> QuotaProjection {
        let used = snapshot.usedPercent
        guard used.isFinite, snapshot.windowMinutes > 0 else { return .insufficientData }
        if used >= 100 { return .alreadyFull }
        if used <= 0 { return .holdsUntilReset }
        let elapsedMinutes = snapshot.windowMinutes - snapshot.minutesUntilReset(at: now)
        guard elapsedMinutes > 0 else { return .insufficientData }
        let ratePerMinute = used / elapsedMinutes
        let minutesToFull = (100 - used) / ratePerMinute
        if minutesToFull < snapshot.minutesUntilReset(at: now) {
            return .emptyAt(now.addingTimeInterval(minutesToFull * 60))
        }
        return .holdsUntilReset
    }
}
