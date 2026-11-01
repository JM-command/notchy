//
//  UsageView.swift
//  Notchy
//
//  Onglet Usage, sur le modèle de l'interface d'Agent Burn (MIT, voir THIRD_PARTY_LICENSES) :
//  sélecteur Général / Claude / Codex, en-tête, gros chiffres, verdict, courbe du quota restant.
//

import Charts
import SwiftUI

/// Hauteurs (pt) pour dimensionner la notch ouverte (voir desiredOpenNotchHeight).
enum UsageLayout {
    static let chrome: CGFloat = 70   // en-tête de la notch + marges
    static let content: CGFloat = 250 // sélecteur, corps, pied de page
    static func height(expanded: Bool) -> CGFloat { chrome + content }
}

private enum UsageTheme {
    static let ahead = Color.green
    static let behind = Color.red
    static let muted = Color.white.opacity(0.62)
    static let card = Color.white.opacity(0.055)
    static let stroke = Color.white.opacity(0.08)
}

struct UsageView: View {
    @ObservedObject private var store = UsageStore.shared
    @EnvironmentObject var vm: BoringViewModel

    var body: some View {
        // Redessiné toutes les 30 s pour que durées, prévisions et âges restent justes.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 8) {
                HarnessTopBar(store: store)
                Group {
                    if store.selection == "general" {
                        GeneralView(store: store, now: context.date)
                    } else {
                        HarnessPanel(store: store, agent: store.selection, now: context.date)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                FooterBar(store: store, agent: store.selection, now: context.date)
            }
        }
        .padding(.horizontal, 4)
        .task { await store.refresh() }
        .onChange(of: store.detailsExpanded) { _, _ in vm.refreshOpenHeight() }
    }
}

// MARK: - Sélecteur

private struct HarnessSelector: View {
    @ObservedObject var store: UsageStore

    private let items: [(id: String, title: String)] = [
        ("general", "Général"), ("claude", "Claude"), ("codex", "Codex"),
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.id) { item in
                Button { store.selection = item.id } label: {
                    Text(item.title)
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6)
                            .fill(store.selection == item.id ? Color.white.opacity(0.16) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(UsageTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(UsageTheme.stroke))
        .frame(width: 300)
    }
}

// MARK: - Panneau d'un harness

private struct HarnessPanel: View {
    @ObservedObject var store: UsageStore
    let agent: String
    let now: Date

    var body: some View {
        switch store.states[agent] ?? .unknown {
        case .unknown:
            VStack(spacing: 6) {
                Spacer()
                Text("Quota inconnu").font(.headline)
                Text("Aucune lecture réussie (CLI, réseau ou connexion).")
                    .font(.caption).foregroundStyle(UsageTheme.muted)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        case .loaded(let quota):
            loadedBody(quota)
        }
    }

    /// Cartes de la session 5 h (Claude) puis de la semaine, ou seulement la semaine.
    private func loadedBody(_ quota: AgentQuota) -> some View {
        let windows = quota.windows.sorted { $0.windowMinutes < $1.windowMinutes }
        let main = windows.last ?? windows.first
        return VStack(alignment: .leading, spacing: 8) {
            if let main {
                let forecast = QuotaForecast(main, at: now)
                if store.detailsExpanded {
                    QuotaDetails(quota: quota, forecast: forecast, window: main)
                } else {
                    VerdictView(forecast: forecast, window: main)
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(windows, id: \.label) { window in
                            let f = QuotaForecast(window, at: now)
                            QuotaCard(
                                agent: agent,
                                title: window.windowMinutes > 600 ? "HEBDOMADAIRE" : "SESSION DE 5 H",
                                forecast: f, window: window,
                                samples: store.journal.cycleSamples(key: UsageStore.key(agent, window), forecast: f),
                                stale: quota.isStale)
                        }
                    }
                }
            }
        }
    }
}

/// Ligne du haut : identité de l'agent à gauche, sélecteur au centre, état de la lecture à droite.
private struct HarnessTopBar: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        ZStack {
            HarnessSelector(store: store)
            if store.selection != "general", case .loaded(let quota) = store.states[store.selection] ?? .unknown {
                HStack {
                    HStack(spacing: 6) {
                        Image("brand-\(store.selection)")
                            .resizable().scaledToFit().frame(width: 22, height: 22)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(store.selection == "claude" ? "Claude" : "Codex")
                                .font(.system(size: 12, weight: .semibold))
                            if let plan = quota.report.plan {
                                Text(plan).font(.system(size: 10)).foregroundStyle(UsageTheme.muted)
                            }
                        }
                    }
                    Spacer()
                    StatusPill(quota: quota, now: .now)
                }
            }
        }
    }
}


private struct HarnessHeader: View {
    let agent: String
    let quota: AgentQuota
    let now: Date

    var body: some View {
        HStack(spacing: 8) {
            Image("brand-\(agent)")
                .resizable().scaledToFit()
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 0) {
                Text(agent == "claude" ? "Claude" : "Codex").font(.system(size: 14, weight: .semibold))
                if let plan = quota.report.plan {
                    Text(plan).font(.system(size: 11)).foregroundStyle(UsageTheme.muted)
                }
            }
            Spacer(minLength: 4)
            StatusPill(quota: quota, now: now)
        }
    }
}

private struct StatusPill: View {
    let quota: AgentQuota
    let now: Date

    var body: some View {
        let color: Color = quota.isStale ? .orange : .green
        Text(quota.isStale ? "Dernière lecture réussie" : "Snapshot CLI")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.16)))
    }
}

private struct SpendRow: View {
    let quota: AgentQuota

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            stat("Dépense totale", UsageFormat.money(quota.report.apiEquivalentPerMonth),
                 "30 derniers jours · équivalent API")
            if let price = quota.report.pricePerMonth {
                stat("Forfait mensuel", UsageFormat.money(price), quota.report.plan ?? "")
            }
        }
    }

    private func stat(_ title: String, _ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 10)).foregroundStyle(UsageTheme.muted)
            Text(value).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(caption).font(.system(size: 9)).foregroundStyle(UsageTheme.muted).lineLimit(1)
        }
    }
}

private struct VerdictView: View {
    let forecast: QuotaForecast
    let window: QuotaSnapshot

    var body: some View {
        let verdict = QuotaVerdict.of(forecast)
        HStack(spacing: 8) {
            Label(headline(verdict), systemImage: icon(verdict))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(color(verdict))
                .lineLimit(1).fixedSize()
            Text(detail(verdict))
                .font(.system(size: 11)).foregroundStyle(UsageTheme.muted)
                .lineLimit(1)
        }
    }

    private func headline(_ v: QuotaVerdict) -> String {
        switch v {
        case .empty: return "Limite atteinte"
        case .noForecast: return "Pas encore de prévision"
        case .roomToSpare: return "De la marge pour continuer à construire"
        case .atRisk: return "Tu risques de vider avant le reset"
        }
    }

    private func icon(_ v: QuotaVerdict) -> String {
        switch v {
        case .empty, .atRisk: return "exclamationmark.triangle"
        case .noForecast: return "clock"
        case .roomToSpare: return "checkmark.circle"
        }
    }

    private func color(_ v: QuotaVerdict) -> Color {
        switch v {
        case .empty, .atRisk: return UsageTheme.behind
        case .noForecast: return UsageTheme.muted
        case .roomToSpare: return UsageTheme.ahead
        }
    }

    private func detail(_ v: QuotaVerdict) -> String {
        switch v {
        case .empty:
            return "Le quota revient \(UsageFormat.dateTime(forecast.reset, window: window))."
        case .noForecast:
            return "Une prévision apparaîtra dès que ce cycle aura enregistré de l'usage."
        case .roomToSpare:
            return "Ton rythme actuel devrait tenir jusqu'au reset."
        case .atRisk(let date):
            var text = "Au rythme actuel, vide vers \(UsageFormat.dateTime(date, window: window))."
            if window.windowMinutes > 600, let day = forecast.dailyAllowance {
                text += " Reste sous \(Int(day.rounded())) % par jour."
            } else if let hour = forecast.hourlyAllowance {
                text += " Ralentis à \(Int(hour.rounded())) % par heure."
            }
            return text
        }
    }
}

// MARK: - Général

private struct GeneralView: View {
    @ObservedObject var store: UsageStore
    let now: Date

    var body: some View {
        let loaded = UsageStore.agents.compactMap { agent -> (String, AgentQuota)? in
            if case .loaded(let quota) = store.states[agent] ?? .unknown { return (agent, quota) }
            return nil
        }
        VStack(alignment: .leading, spacing: 10) {
            if loaded.isEmpty {
                Spacer()
                Text("Aucune donnée pour l'instant").font(.headline).frame(maxWidth: .infinity)
                Spacer()
            } else {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Dépense totale").font(.system(size: 11)).foregroundStyle(UsageTheme.muted)
                        Text(UsageFormat.money(loaded.map { $0.1.report.apiEquivalentPerMonth }.reduce(0, +)))
                            .font(.system(size: 30, weight: .medium, design: .rounded)).monospacedDigit()
                        Text("30 derniers jours · équivalent API")
                            .font(.system(size: 10)).foregroundStyle(UsageTheme.muted)
                    }
                    Spacer()
                    if let today = store.todayCost {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("Aujourd'hui").font(.system(size: 11)).foregroundStyle(UsageTheme.muted)
                            Text(UsageFormat.money(today))
                                .font(.system(size: 18, weight: .semibold, design: .rounded)).monospacedDigit()
                        }
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    ForEach(loaded, id: \.0) { agent, quota in
                        card(agent: agent, quota: quota)
                    }
                }
            }
        }
        .padding(.horizontal, 2)
    }

    private func card(agent: String, quota: AgentQuota) -> some View {
        let window = quota.windows.last
        let forecast = window.map { QuotaForecast($0, at: now) }
        return Button { store.selection = agent } label: {
            VStack(alignment: .leading, spacing: 8) {
                HarnessHeader(agent: agent, quota: quota, now: now)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(forecast.map { $0.remaining.formatted(.number.precision(.fractionLength(0))) } ?? "?")
                        .font(.system(size: 34, weight: .medium, design: .rounded)).monospacedDigit()
                    Text("% restant").font(.system(size: 12)).foregroundStyle(UsageTheme.muted)
                    Spacer()
                    if let window {
                        Text(UsageFormat.windowTitle(window)).font(.system(size: 10)).foregroundStyle(UsageTheme.muted)
                    }
                }
                Text("\(UsageFormat.money(quota.report.apiEquivalentPerMonth)) sur 30 jours")
                    .font(.system(size: 11)).foregroundStyle(UsageTheme.muted)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(UsageTheme.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(UsageTheme.stroke))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pied de page

private struct FooterBar: View {
    @ObservedObject var store: UsageStore
    let agent: String
    let now: Date

    private var readAt: Date? {
        var dates: [Date] = []
        for name in (agent == "general" ? UsageStore.agents : [agent]) {
            if case .loaded(let quota) = store.states[name] ?? .unknown { dates.append(quota.readAt) }
        }
        return dates.min()
    }

    private var stale: Bool {
        (agent == "general" ? UsageStore.agents : [agent]).contains { store.states[$0]?.isStale == true }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(stale ? Color.orange : Color.green).frame(width: 6, height: 6)
            Text(label).font(.system(size: 10)).foregroundStyle(UsageTheme.muted)
            Button {
                Task { await store.refresh() }
            } label: {
                if store.isRefreshing {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(UsageTheme.muted)
            Spacer()
            if agent != "general" {
                Button { withAnimation(.easeInOut(duration: 0.2)) { store.detailsExpanded.toggle() } } label: {
                    HStack(spacing: 3) {
                        Text("Détails")
                        Image(systemName: store.detailsExpanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.system(size: 10))
                }
                .buttonStyle(.plain)
                .foregroundStyle(UsageTheme.muted)
            }
        }
    }

    private var label: String {
        guard let readAt else { return "Aucune lecture" }
        let minutes = Int(max(now.timeIntervalSince(readAt), 0) / 60)
        let age = minutes < 1 ? "à l'instant" : "il y a \(minutes) min"
        return stale ? "Dernière lecture réussie \(age)" : "Mis à jour \(age)"
    }
}

// MARK: - Formats

enum UsageFormat {
    static func money(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return "\(formatter.string(from: NSNumber(value: value)) ?? "?") $"
    }

    static func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR")))
    }

    static func windowTitle(_ window: QuotaSnapshot) -> String {
        window.windowMinutes > 600 ? "Limite hebdomadaire" : "Limite 5 h"
    }

    static func dateTime(_ date: Date, window: QuotaSnapshot) -> String {
        let style: Date.FormatStyle = window.windowMinutes > 600
            ? .dateTime.weekday(.abbreviated).hour().minute()
            : .dateTime.hour().minute()
        return date.formatted(style.locale(Locale(identifier: "fr_FR")))
    }

    /// Libellés de l'axe X, alignés sur la fenêtre réelle : le milieu de la partie visible de chaque
    /// jour (hebdo, seulement si elle fait au moins un demi-jour) ou chaque heure pleine (5 h).
    /// Limites de jours (ou d'heures pour 5 h) strictement dans la fenêtre : lignes de grille verticales.
    static func gridDates(_ forecast: QuotaForecast) -> [Date] {
        let calendar = Calendar.current
        let hourly = forecast.duration <= 36_000
        var result: [Date] = []
        var cursor = hourly
            ? (calendar.dateInterval(of: .hour, for: forecast.start)?.start ?? forecast.start)
            : calendar.startOfDay(for: forecast.start)
        while cursor < forecast.reset, result.count < 14 {
            if cursor > forecast.start { result.append(cursor) }
            guard let next = calendar.date(byAdding: hourly ? .hour : .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    /// Jour courant borné à la fenêtre (nil pour une fenêtre de quelques heures).
    static func currentDayUnused(_ forecast: QuotaForecast) -> (start: Date, end: Date)? {
        guard forecast.duration > 36_000 else { return nil }
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: forecast.observedAt)
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return (max(day, forecast.start), min(next, forecast.reset))
    }

    static func axisDates(_ forecast: QuotaForecast) -> [Date] {
        let calendar = Calendar.current
        if forecast.duration <= 36_000 {
            var result: [Date] = []
            var cursor = calendar.dateInterval(of: .hour, for: forecast.start)?.start ?? forecast.start
            while cursor <= forecast.reset, result.count < 12 {
                if cursor > forecast.start, cursor < forecast.reset { result.append(cursor) }
                guard let next = calendar.date(byAdding: .hour, value: 1, to: cursor) else { break }
                cursor = next
            }
            return result
        }
        var result: [Date] = []
        var dayStart = calendar.startOfDay(for: forecast.start)
        while dayStart < forecast.reset, result.count < 12 {
            guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { break }
            let from = max(dayStart, forecast.start), to = min(dayEnd, forecast.reset)
            if to.timeIntervalSince(from) >= 43_200 {
                result.append(from.addingTimeInterval(to.timeIntervalSince(from) / 2))
            }
            dayStart = dayEnd
        }
        return result
    }

    static func axisLabel(_ date: Date, window: QuotaSnapshot) -> String {
        if window.windowMinutes > 600 {
            return date.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "fr_FR")))
        }
        return date.formatted(.dateTime.hour().locale(Locale(identifier: "fr_FR")))
    }
}
