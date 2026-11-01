//
//  UsageView.swift
//  Notchy
//
//  Onglet Usage : limites Claude et Codex, rythme attendu vs réel, vide prévu, fraîcheur de la lecture.
//

import SwiftUI

/// Hauteurs estimées (pt) pour dimensionner la notch ouverte (voir desiredOpenNotchHeight).
enum UsageLayout {
    static let chrome: CGFloat = 70      // en-tête de la notch + marges
    static let cardChrome: CGFloat = 20 + 44 + 18  // padding, titre + anneau, ligne de fraîcheur
    static let row: CGFloat = 46
    static let footer: CGFloat = 22

    static func height(rows: Int) -> CGFloat {
        chrome + cardChrome + CGFloat(rows) * row + footer
    }
}

struct UsageView: View {
    @ObservedObject private var store = UsageStore.shared
    @EnvironmentObject var vm: BoringViewModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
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
        .onChange(of: store.maxWindowRows) { _, _ in vm.refreshOpenHeight() }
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
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                QuotaRing(fraction: state.usedFraction, lineWidth: 4)
                    .frame(width: 36, height: 36)
                    .opacity(state.isStale ? 0.55 : 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline)
                    if case .loaded(let quota) = state, let plan = quota.report.plan {
                        Text(plan).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            switch state {
            case .unknown:
                Text("Quota inconnu").font(.caption).foregroundStyle(.secondary)
                Text("Aucune lecture réussie (CLI, réseau ou connexion)").font(.caption2).foregroundStyle(.tertiary)
            case .loaded(let quota):
                // Redessiné toutes les 30 s pour que les durées et la projection restent justes.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(quota.windows, id: \.label) { window in
                            WindowRow(window: window, now: context.date)
                        }
                        FreshnessLine(quota: quota, now: context.date)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
    }
}

/// Barre « attendu vs réel » : remplissage = usage réel, repère blanc = part de la fenêtre écoulée.
private struct WindowRow: View {
    let window: QuotaSnapshot
    let now: Date

    private var expected: Double { window.elapsedPercent(at: now) }
    private var pace: QuotaPace { .of(used: window.usedPercent, expected: expected) }
    private var paceColor: Color { pace == .ahead ? .green : .red }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(window.label) · \(Int(window.usedPercent.rounded())) %").font(.caption).bold()
                Spacer()
                Text("reset dans \(Self.duration(minutes: window.minutesUntilReset(at: now)))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(paceColor)
                        .frame(width: max(geo.size.width * window.usedPercent / 100, 3))
                    Rectangle().fill(Color.white)
                        .frame(width: 2, height: 10)
                        .offset(x: min(max(geo.size.width * expected / 100 - 1, 0), geo.size.width - 2))
                }
            }
            .frame(height: 6)
            HStack {
                Text(pace == .ahead ? "en avance" : "en retard")
                    .foregroundStyle(paceColor)
                Text("(attendu \(Int(expected.rounded())) %)").foregroundStyle(.secondary)
                Spacer()
                Text(Self.projectionText(QuotaProjector.project(window, at: now)))
                    .foregroundStyle(.secondary)
            }
            .font(.caption2)
        }
    }

    static func projectionText(_ projection: QuotaProjection) -> String {
        switch projection {
        case .alreadyFull: return "déjà vide"
        case .holdsUntilReset: return "tient jusqu'au reset"
        case .insufficientData: return "projection indisponible"
        case .emptyAt(let date): return "vide vers \(date.formatted(.dateTime.hour().minute()))"
        }
    }

    static func duration(minutes: Double) -> String {
        let total = max(Int(minutes.rounded()), 0)
        let days = total / 1440, hours = (total % 1440) / 60, mins = total % 60
        if days > 0 { return "\(days) j \(hours) h" }
        if hours > 0 { return "\(hours) h \(mins) min" }
        return "\(mins) min"
    }
}

/// Point vert « mis à jour il y a X min », orange « dernière lecture réussie il y a X min ».
private struct FreshnessLine: View {
    let quota: AgentQuota
    let now: Date

    private var age: String {
        let minutes = Int(max(now.timeIntervalSince(quota.readAt), 0) / 60)
        return minutes < 1 ? "à l'instant" : "il y a \(minutes) min"
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(quota.isStale ? Color.orange : Color.green).frame(width: 6, height: 6)
            Text(quota.isStale ? "dernière lecture réussie \(age)" : "mis à jour \(age)")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}
