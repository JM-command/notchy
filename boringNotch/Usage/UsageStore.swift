//
//  UsageStore.swift
//  Notchy
//
//  État des quotas Claude et Codex. Rafraîchi au plus toutes les 60 s.
//  Un échec ou un JSON invalide passe l'agent en .unknown : jamais d'ancienne valeur présentée comme fraîche.
//

import Foundation
import SwiftUI

enum QuotaState: Equatable {
    case unknown
    case loaded(HarnessReport, QuotaWindow, Date)

    var usedFraction: Double? {
        if case .loaded(_, let window, _) = self { return window.usedPercent / 100 }
        return nil
    }
}

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    static let agents = ["claude", "codex"]
    static let refreshInterval: TimeInterval = 60
    static let summaryInterval: TimeInterval = 600

    @Published private(set) var states: [String: QuotaState] = [:]
    @Published private(set) var todayCost: Double?
    @Published private(set) var isRefreshing = false

    private var loop: Task<Void, Never>?
    private var lastRefresh: Date?
    private var lastSummary: Date?

    private init() {
        for agent in Self.agents { states[agent] = .unknown }
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(Self.refreshInterval))
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// Ignoré si le dernier rafraîchissement date de moins de 60 s.
    func refresh() async {
        if let lastRefresh, Date().timeIntervalSince(lastRefresh) < Self.refreshInterval - 1 { return }
        guard !isRefreshing else { return }
        isRefreshing = true
        lastRefresh = Date()
        defer { isRefreshing = false }

        for agent in Self.agents {
            guard !Task.isCancelled else { return }
            do {
                let report = try await AgentBurnClient.harness(agent)
                if report.liveLimits, let window = report.window, window.isValid {
                    states[agent] = .loaded(report, window, Date())
                } else {
                    states[agent] = .unknown
                }
            } catch {
                if Task.isCancelled { return }
                states[agent] = .unknown
            }
        }

        if lastSummary == nil || Date().timeIntervalSince(lastSummary!) >= Self.summaryInterval {
            lastSummary = Date()
            if let summary = try? await AgentBurnClient.summary("today"), summary.totals.totalCost.isFinite {
                todayCost = summary.totals.totalCost
            } else {
                todayCost = nil
            }
        }
    }

    /// Fraction d'usage la plus élevée parmi les agents connus, nil si tout est inconnu.
    var worstFraction: Double? {
        states.values.compactMap(\.usedFraction).max()
    }
}
