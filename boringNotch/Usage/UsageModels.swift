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
    let topModels: [ModelSpend]?
}

struct ModelSpend: Decodable, Sendable, Equatable {
    let model: String
    let cost: Double
    let tokens: UInt64
}

struct SummaryTotals: Decodable, Sendable, Equatable {
    let totalCost: Double
    let totalTokens: UInt64
}

/// Compte Claude vu par `summary today --value` : fenêtre 5 h et hebdo avec leur heure de reset.
struct ClaudeAccount: Decodable, Sendable, Equatable {
    let sessionUsedPercent: Double
    let sessionResetsAtMs: Double
    let weeklyUsedPercent: Double
    let weeklyResetsAtMs: Double
}

struct SummaryReport: Decodable, Sendable, Equatable {
    let totals: SummaryTotals
    let claudeAccount: ClaudeAccount?

    private enum CodingKeys: String, CodingKey { case totals, claudeAccount }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        totals = try container.decode(SummaryTotals.self, forKey: .totals)
        // Champ optionnel : un format inattendu ne doit pas invalider le reste du rapport.
        claudeAccount = try? container.decodeIfPresent(ClaudeAccount.self, forKey: .claudeAccount)
    }
}
