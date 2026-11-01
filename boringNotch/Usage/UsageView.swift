//
//  UsageView.swift
//  Notchy
//
//  Onglet Usage : limites Claude et Codex, temps avant reset, dépense équivalente API.
//

import SwiftUI

struct UsageView: View {
    @ObservedObject private var store = UsageStore.shared

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ForEach(UsageStore.agents, id: \.self) { agent in
                    AgentQuotaCard(agent: agent, state: store.states[agent] ?? .unknown)
                }
            }
            HStack {
                if let cost = store.todayCost {
                    Text("Aujourd'hui : \(Self.money(cost)) équivalent API")
                } else {
                    Text("Dépense du jour : inconnue")
                }
                Spacer()
                if store.isRefreshing { ProgressView().controlSize(.mini) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .task { await store.refresh() }
    }

    static func money(_ value: Double) -> String {
        String(format: "%.2f $", value)
    }
}

private struct AgentQuotaCard: View {
    let agent: String
    let state: QuotaState

    private var title: String { agent == "claude" ? "Claude" : "Codex" }

    var body: some View {
        HStack(spacing: 10) {
            QuotaRing(fraction: state.usedFraction, lineWidth: 4)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                switch state {
                case .unknown:
                    Text("Quota inconnu").font(.caption).foregroundStyle(.secondary)
                    Text("CLI, réseau ou connexion indisponible").font(.caption2).foregroundStyle(.tertiary)
                case .loaded(let report, let window, _):
                    Text("\(Int(window.usedPercent)) % utilisé"
                         + (report.plan.map { " · \($0)" } ?? ""))
                        .font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                    Text("Reset dans \(Self.duration(minutes: window.minutesUntilReset))")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("\(UsageView.money(window.apiEquivalentSpent)) cette fenêtre")
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(minWidth: 0)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
    }

    static func duration(minutes: Double) -> String {
        let total = max(Int(minutes.rounded()), 0)
        let days = total / 1440, hours = (total % 1440) / 60, mins = total % 60
        if days > 0 { return "\(days) j \(hours) h" }
        if hours > 0 { return "\(hours) h \(mins) min" }
        return "\(mins) min"
    }
}
