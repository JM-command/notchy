//
//  QuotaCards.swift
//  Notchy
//
//  Cartes de quota de l'onglet Usage, sur le modèle des cartes d'Agent Burn (MIT) : titre et reset,
//  gros pourcentage restant, pastille d'écart au rythme, courbe enregistrée en marches avec la surface
//  d'écart, prévision, rythme régulier, marqueur « Maintenant » et ligne de reset.
//

import Charts
import SwiftUI

enum AgentColor {
    static func of(_ agent: String) -> Color {
        agent == "claude"
            ? Color(red: 0.96, green: 0.62, blue: 0.30)
            : Color(red: 0.30, green: 0.58, blue: 0.98)
    }
}

/// Une fenêtre de quota : en-tête, pourcentage, pastille et courbe.
struct QuotaCard: View {
    let agent: String
    let title: String
    let forecast: QuotaForecast
    let window: QuotaSnapshot
    let samples: [QuotaSample]
    let stale: Bool

    private var badge: (text: String, ahead: Bool) { QuotaText.paceBadge(delta: forecast.paceDelta) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(title).font(.system(size: 9, weight: .semibold)).tracking(0.6)
                    .foregroundStyle(UsageThemeShared.muted)
                Spacer(minLength: 4)
                Text("Reset dans").foregroundStyle(UsageThemeShared.muted)
                Text(QuotaText.resetIn(forecast.reset.timeIntervalSince(forecast.observedAt)))
                    .fontWeight(.semibold)
            }
            .font(.system(size: 10))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(forecast.remaining.formatted(.number.precision(.fractionLength(0))))
                    .font(.system(size: 30, weight: .medium, design: .rounded)).monospacedDigit()
                    .lineLimit(1).fixedSize()
                    .opacity(stale ? 0.6 : 1)
                Text("% restant").font(.system(size: 11)).foregroundStyle(UsageThemeShared.muted)
                    .lineLimit(1).fixedSize()
                Spacer(minLength: 4)
                Text(badge.text)
                    .font(.system(size: 10, weight: .semibold)).lineLimit(1)
                    .foregroundStyle(badge.ahead ? Color.green : Color.red)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill((badge.ahead ? Color.green : Color.red).opacity(0.16)))
            }
            QuotaCardChart(agent: agent, forecast: forecast, window: window, samples: samples)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(UsageThemeShared.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(UsageThemeShared.stroke))
    }
}

enum UsageThemeShared {
    static let muted = Color.white.opacity(0.62)
    static let card = Color.white.opacity(0.055)
    static let stroke = Color.white.opacity(0.08)
}

/// Courbe d'un quota. Rien n'est dessiné sans donnée : seulement le rythme régulier et le dernier relevé.
struct QuotaCardChart: View {
    let agent: String
    let forecast: QuotaForecast
    let window: QuotaSnapshot
    let samples: [QuotaSample]

    private var color: Color { AgentColor.of(agent) }
    private var weekly: Bool { window.windowMinutes > 600 }

    /// Relevés du cycle + point « maintenant », en marches jusqu'à maintenant.
    private var points: [QuotaSample] {
        var list = samples.filter { $0.date <= forecast.observedAt }
        list.append(QuotaSample(date: forecast.observedAt, remaining: forecast.remaining))
        return QuotaChartMath.stepPoints(list, until: forecast.observedAt)
    }

    private var segments: [QuotaSegment] { QuotaChartMath.segments(points, forecast: forecast) }
    private var runsOut: Bool { forecast.runOutDate != nil }
    private var forecastColor: Color { runsOut ? .red : color }

    private var paceLabelDate: Date {
        forecast.start.addingTimeInterval(forecast.duration * (forecast.paceDelta >= 0 ? 0.55 : 0.3))
    }

    var body: some View {
        Chart {
            RuleMark(x: .value("Début", forecast.start)).foregroundStyle(.clear)
            RuleMark(x: .value("Reset", forecast.reset))
                .foregroundStyle(UsageThemeShared.muted.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                ForEach([segment.from, segment.to], id: \.date) { sample in
                    AreaMark(
                        x: .value("Date", sample.date),
                        yStart: .value("Rythme", forecast.idealRemaining(at: sample.date)),
                        yEnd: .value("Restant", sample.remaining),
                        series: .value("s", "band\(index)"))
                    .foregroundStyle((segment.ahead ? Color.green : Color.red).opacity(0.2))
                    .interpolationMethod(.linear)
                }
            }

            ForEach([forecast.start, forecast.reset], id: \.self) { date in
                LineMark(x: .value("Date", date), y: .value("Restant", forecast.idealRemaining(at: date)),
                         series: .value("s", "ideal"))
                    .foregroundStyle(UsageThemeShared.muted)
                    .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [3, 4]))
            }
            PointMark(x: .value("Date", paceLabelDate),
                      y: .value("Restant", forecast.idealRemaining(at: paceLabelDate)))
                .symbolSize(0)
                .annotation(position: forecast.paceDelta >= 0 ? .bottomLeading : .topTrailing, spacing: 2,
                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                    Text("rythme régulier").font(.system(size: 9))
                        .foregroundStyle(UsageThemeShared.muted).fixedSize()
                }

            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                ForEach([segment.from, segment.to], id: \.date) { sample in
                    LineMark(x: .value("Date", sample.date), y: .value("Restant", sample.remaining),
                             series: .value("s", "rec\(index)"))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.linear)
                }
            }

            if let end = forecast.forecastEnd {
                ForEach([0, 1], id: \.self) { i in
                    LineMark(x: .value("Date", i == 0 ? forecast.observedAt : end.date),
                             y: .value("Restant", i == 0 ? forecast.remaining : end.remaining),
                             series: .value("s", "forecast"))
                        .foregroundStyle(forecastColor.opacity(0.85))
                        .lineStyle(StrokeStyle(lineWidth: 1.75, dash: [5, 4]))
                }
                PointMark(x: .value("Date", end.date), y: .value("Restant", end.remaining))
                    .symbol {
                        Circle().strokeBorder(forecastColor, lineWidth: 1.5)
                            .background(Circle().fill(Color.black)).frame(width: 6, height: 6)
                    }
                    .annotation(
                        position: runsOut ? .topTrailing : (end.remaining >= 30 ? .bottomLeading : .topLeading),
                        spacing: 3, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                    ) {
                        Text(runsOut
                             ? "Vide \(UsageFormat.dateTime(end.date, window: window))"
                             : "~\(QuotaText.number(end.remaining)) % au reset")
                            .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(forecastColor).fixedSize()
                    }
            }

            RuleMark(x: .value("Date", forecast.observedAt), yStart: .value("Bas", 0.0), yEnd: .value("Haut", 100.0))
                .foregroundStyle(color.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .annotation(position: .top, spacing: 2,
                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                    Text("Maintenant").font(.system(size: 9, weight: .semibold)).foregroundStyle(color).fixedSize()
                }
            PointMark(x: .value("Date", forecast.observedAt), y: .value("Restant", forecast.remaining))
                .foregroundStyle(color).symbolSize(40)
        }
        .chartXScale(domain: forecast.start...forecast.reset, range: .plotDimension(endPadding: 0))
        .chartYScale(domain: 0.0...100.0, range: .plotDimension(endPadding: 14))
        .chartYAxis {
            AxisMarks(position: .leading, values: [0.0, 100.0]) { value in
                let base = (value.as(Double.self) ?? 0) == 0
                AxisGridLine(stroke: StrokeStyle(lineWidth: base ? 1 : 0.5, dash: base ? [] : [3, 5]))
                    .foregroundStyle(Color.white.opacity(base ? 0.2 : 0.14))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text("\(Int(v))%").font(.system(size: 8.5)).foregroundStyle(UsageThemeShared.muted)
                            .monospacedDigit()
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: UsageFormat.gridDates(forecast)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.white.opacity(0.07))
            }
            AxisMarks(values: [forecast.start, forecast.reset]) { value in
                AxisValueLabel(anchor: value.index == 0 ? .topLeading : .topTrailing,
                               collisionResolution: .disabled) {
                    if let date = value.as(Date.self) {
                        Text(edgeLabel(date, isStart: value.index == 0))
                            .font(.system(size: 8.5)).foregroundStyle(UsageThemeShared.muted).monospacedDigit()
                    }
                }
            }
        }
        .frame(height: 88)
    }

    private func edgeLabel(_ date: Date, isStart: Bool) -> String {
        let fr = Locale(identifier: "fr_FR")
        if weekly {
            return isStart
                ? date.formatted(.dateTime.weekday(.abbreviated).day().locale(fr))
                : date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(fr))
        }
        return date.formatted(.dateTime.hour().minute().locale(fr))
    }
}

/// Détails repliables : remplacent les cartes quand ils sont ouverts, sans défilement.
struct QuotaDetails: View {
    let quota: AgentQuota
    let forecast: QuotaForecast
    let window: QuotaSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            column(title: "Fenêtre", rows: windowRows)
            column(title: "Dépenses", rows: spendRows)
        }
    }

    private var windowRows: [(String, String)] {
        var rows = [("Reset", UsageFormat.dateTime(forecast.reset, window: window))]
        if window.windowMinutes > 600, let day = forecast.dailyAllowance {
            rows.append(("Rythme conseillé", "\(UsageFormat.decimal(day)) % par jour"))
        } else if let hour = forecast.hourlyAllowance {
            rows.append(("Rythme conseillé", "\(UsageFormat.decimal(hour)) % par heure"))
        }
        if let left = forecast.projectedRemaining {
            rows.append(("Restant prévu au reset", String(format: "%.0f %%", left)))
        }
        if let credits = quota.report.resetCreditsAvailable {
            rows.append(("Remises à zéro", "\(credits)"))
        }
        return rows
    }

    private var spendRows: [(String, String)] {
        var rows = [("Dépense totale (30 j)", UsageFormat.money(quota.report.apiEquivalentPerMonth))]
        if let price = quota.report.pricePerMonth {
            rows.append(("Forfait mensuel", UsageFormat.money(price)))
        }
        for model in (quota.report.topModels ?? []).prefix(2) {
            rows.append((model.model, UsageFormat.money(model.cost)))
        }
        return rows
    }

    private func column(title: String, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12, weight: .semibold))
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack {
                    Text(row.0).foregroundStyle(UsageThemeShared.muted).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(row.1).monospacedDigit().lineLimit(1)
                }
                .font(.system(size: 11))
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(UsageThemeShared.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(UsageThemeShared.stroke))
    }
}
