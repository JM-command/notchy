//
//  QuotaRing.swift
//  Notchy
//
//  Anneau de quota pour la notch fermée : l'arc montre le quota RESTANT (plein = beaucoup),
//  vert puis orange puis rouge quand il baisse, avec l'initiale de l'agent le plus bas.
//  nil = état inconnu (anneau grisé avec « ? »).
//

import SwiftUI

struct QuotaRing: View {
    /// Quota restant entre 0 et 1.
    let remaining: Double?
    var letter: String?
    var lineWidth: CGFloat = 2

    private var color: Color {
        guard let remaining else { return .gray }
        switch QuotaLevel.of(remaining: remaining) {
        case .good: return .green
        case .warning: return .orange
        case .critical: return .red
        }
    }

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.18), lineWidth: lineWidth)
            if let remaining {
                Circle()
                    .trim(from: 0, to: min(max(remaining, 0.02), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if let letter {
                    Text(letter)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                }
            } else {
                Text("?")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.gray)
            }
        }
        .animation(.smooth, value: remaining)
        .accessibilityLabel(remaining.map { "Quota restant \(Int($0 * 100)) %" } ?? "Quota inconnu")
    }
}

/// Anneau relié au UsageStore, pour la barre fermée.
struct ClosedQuotaRing: View {
    @ObservedObject private var store = UsageStore.shared
    var body: some View {
        let worst = store.worst
        QuotaRing(remaining: worst?.remaining, letter: worst.map { QuotaWorst.initial($0.agent) })
            .opacity(store.states.values.contains(where: \.isStale) ? 0.55 : 1)
    }
}
