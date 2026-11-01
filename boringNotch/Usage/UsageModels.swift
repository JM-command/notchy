//
//  UsageModels.swift
//  Notchy
//
//  Modèles du JSON d'Agent Burn (`harness <agent> --json`, `summary today --json`).
//  Schéma figé en exécutant le CLI v20.0.21 ; seuls les champs utilisés sont décodés.
//  Dérivé de Usage.swift d'Agent Burn (MIT, ryoppippi / Melvynx), voir THIRD_PARTY_LICENSES.
//

import Foundation

struct QuotaWindow: Decodable, Sendable, Equatable {
    let windowMinutes: Double
    let usedPercent: Double
    let elapsedPercent: Double
    let apiEquivalentSpent: Double

    var isValid: Bool {
        windowMinutes.isFinite && windowMinutes > 0
            && usedPercent.isFinite && (0...100).contains(usedPercent)
            && elapsedPercent.isFinite && (0...100).contains(elapsedPercent)
            && apiEquivalentSpent.isFinite
    }

    /// Minutes restantes avant la remise à zéro de la fenêtre.
    var minutesUntilReset: Double {
        windowMinutes * (1 - elapsedPercent / 100)
    }
}

struct HarnessReport: Decodable, Sendable, Equatable {
    let agent: String
    let plan: String?
    let liveLimits: Bool
    let window: QuotaWindow?
    let apiEquivalentPerMonth: Double
    let pricePerMonth: Double?
    let resetCreditsAvailable: Int?
}

struct SummaryTotals: Decodable, Sendable, Equatable {
    let totalCost: Double
    let totalTokens: UInt64
}

struct SummaryReport: Decodable, Sendable, Equatable {
    let totals: SummaryTotals
}
