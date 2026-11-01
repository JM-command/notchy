//
//  UsageStore.swift
//  Notchy
//
//  État des quotas Claude et Codex. Rafraîchi au plus toutes les 60 s.
//  Un échec garde la dernière lecture réussie, marquée périmée avec son âge. Sans aucune
//  lecture réussie, l'état reste .unknown : jamais de valeur inventée.
//

import Foundation
import SwiftUI

struct AgentQuota: Equatable {
    let report: HarnessReport
    let windows: [QuotaSnapshot]
    let readAt: Date
    /// Le dernier rafraîchissement a échoué : les valeurs viennent d'une lecture plus ancienne.
    var isStale: Bool
}

enum QuotaState: Equatable {
    case unknown
    case loaded(AgentQuota)

    /// Plus forte utilisation parmi les fenêtres connues (5 h ou hebdo).
    /// Quota restant (0 à 1) de la fenêtre la plus entamée.
    var remainingFraction: Double? { usedFraction.map { 1 - $0 } }

    var usedFraction: Double? {
        guard case .loaded(let quota) = self else { return nil }
        return quota.windows.map(\.usedPercent).max().map { $0 / 100 }
    }

    var isStale: Bool {
        if case .loaded(let quota) = self { return quota.isStale }
        return false
    }
}

@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    static let agents = ["claude", "codex"]
    static let refreshInterval: TimeInterval = 60

    @Published private(set) var states: [String: QuotaState] = [:]
    @Published private(set) var todayCost: Double?
    @Published private(set) var isRefreshing = false
    /// Historique local des relevés (date, % restant), enregistré à chaque lecture réussie.
    /// Choix de l'interface : "general", "claude" ou "codex", fenêtre "weekly" ou "5h", détails ouverts.
    @Published var selection = "claude"
    @Published var windowKey = "weekly"
    @Published var detailsExpanded = false
    @Published private(set) var journal = QuotaJournal.load()

    private var loop: Task<Void, Never>?
    private var lastRefresh: Date?
    private var importedModification: Date?

    private init() {
        for agent in Self.agents { states[agent] = .unknown }
    }

    func start() {
        guard loop == nil else { return }
        #if DEBUG
        if DemoMode.isOn {
            let demo = DemoMode.usage()
            states = demo.states
            journal = demo.journal
            todayCost = demo.cost
            return
        }
        #endif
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
        #if DEBUG
        if DemoMode.isOn { return }
        #endif
        if let lastRefresh, Date().timeIntervalSince(lastRefresh) < Self.refreshInterval - 1 { return }
        guard !isRefreshing else { return }
        isRefreshing = true
        lastRefresh = Date()
        defer { isRefreshing = false }

        await importAgentBurnHistory()
        let summary = try? await AgentBurnClient.summary("today")
        if Task.isCancelled { return }
        if let cost = summary?.totals.totalCost, cost.isFinite { todayCost = cost } else { todayCost = nil }

        for agent in Self.agents {
            guard !Task.isCancelled else { return }
            do {
                let report = try await AgentBurnClient.harness(agent)
                guard report.liveLimits, let window = report.window, window.isValid else {
                    markFailed(agent)
                    continue
                }
                let now = Date()
                var windows: [QuotaSnapshot] = []
                var fresh: [QuotaSnapshot] = []
                if agent == "claude", let session = Self.sessionSnapshot(summary?.claudeAccount, now: now) {
                    windows.append(session)
                    fresh.append(session)
                } else if agent == "claude", let kept = Self.keptSessionSnapshot(states[agent], now: now) {
                    windows.append(kept)
                }
                let weekly = QuotaSnapshot(
                    label: "Hebdo", usedPercent: window.usedPercent, windowMinutes: window.windowMinutes,
                    resetAt: now.addingTimeInterval(window.minutesUntilReset * 60))
                windows.append(weekly)
                fresh.append(weekly)
                for snapshot in fresh {
                    journal.record(
                        QuotaSample(date: now, remaining: 100 - snapshot.usedPercent),
                        key: Self.key(agent, snapshot))
                }
                QuotaJournal.save(journal)
                states[agent] = .loaded(AgentQuota(report: report, windows: windows, readAt: now, isStale: false))
            } catch {
                if Task.isCancelled { return }
                markFailed(agent)
            }
        }
    }

    /// Reprend l'historique des quotas qu'Agent Burn enregistre déjà (dates et pourcentages seulement),
    /// quand l'app est installée. Relu seulement si le fichier a changé.
    private func importAgentBurnHistory() async {
        guard let url = AgentBurnHistory.fileURL,
              let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
              modified != importedModification
        else { return }
        let since = Date().addingTimeInterval(-QuotaJournalData.maxAge)
        let imported = await Task.detached(priority: .utility) { () -> [String: [QuotaSample]] in
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
            return AgentBurnHistory.parse(text, since: since)
        }.value
        guard !imported.isEmpty else { return }
        for (key, samples) in imported { journal.merge(samples, key: key) }
        importedModification = modified
        QuotaJournal.save(journal)
    }

    /// Clé de série du journal : "claude.5h", "claude.weekly".
    static func key(_ agent: String, _ snapshot: QuotaSnapshot) -> String {
        "\(agent).\(snapshot.label == "Hebdo" ? "weekly" : "5h")"
    }

    /// Garde la dernière lecture réussie en la marquant périmée ; .unknown si elle n'existe pas.
    private func markFailed(_ agent: String) {
        guard case .loaded(var quota) = states[agent] ?? .unknown else { return }
        quota.isStale = true
        states[agent] = .loaded(quota)
    }

    /// Fenêtre 5 h du compte Claude, seulement si la lecture est plausible et pas déjà terminée.
    private static func sessionSnapshot(_ account: ClaudeAccount?, now: Date) -> QuotaSnapshot? {
        guard let account, account.sessionUsedPercent.isFinite, (0...100).contains(account.sessionUsedPercent),
              account.sessionResetsAtMs.isFinite
        else { return nil }
        let resetAt = Date(timeIntervalSince1970: account.sessionResetsAtMs / 1000)
        let remaining = resetAt.timeIntervalSince(now) / 60
        guard remaining > 0, remaining <= 300 + 1 else { return nil }
        return QuotaSnapshot(label: "5 h", usedPercent: account.sessionUsedPercent, windowMinutes: 300, resetAt: resetAt)
    }

    /// Si le résumé a échoué mais que la 5 h précédente n'est pas finie, on la garde (affichée périmée par l'âge de lecture).
    private static func keptSessionSnapshot(_ state: QuotaState?, now: Date) -> QuotaSnapshot? {
        guard case .loaded(let quota) = state ?? .unknown,
              let session = quota.windows.first(where: { $0.label == "5 h" }),
              session.resetAt > now
        else { return nil }
        return session
    }

    /// Agent au quota restant le plus bas (le « pire »), nil si tout est inconnu.
    var worst: (agent: String, remaining: Double)? {
        QuotaWorst.pick(Self.agents.compactMap { agent in
            states[agent]?.remainingFraction.map { (agent: agent, remaining: $0) }
        })
    }

    /// Nombre de fenêtres de la carte la plus haute, pour dimensionner la notch ouverte.
    var maxWindowRows: Int {
        max(1, states.values.map { state -> Int in
            if case .loaded(let quota) = state { return quota.windows.count }
            return 1
        }.max() ?? 1)
    }
}
