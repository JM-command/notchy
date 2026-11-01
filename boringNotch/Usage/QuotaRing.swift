//
//  QuotaRing.swift
//  Notchy
//
//  Anneau de quota pour la notch fermée. nil = état inconnu (anneau grisé).
//

import SwiftUI

struct QuotaRing: View {
    let fraction: Double?
    var lineWidth: CGFloat = 2.5

    private var color: Color {
        guard let fraction else { return .gray }
        switch fraction {
        case ..<0.6: return .green
        case ..<0.85: return .orange
        default: return .red
        }
    }

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.18), lineWidth: lineWidth)
            if let fraction {
                Circle()
                    .trim(from: 0, to: min(max(fraction, 0.02), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                Text("?")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.gray)
            }
        }
        .animation(.smooth, value: fraction)
        .accessibilityLabel(fraction.map { "Quota utilisé \(Int($0 * 100)) %" } ?? "Quota inconnu")
    }
}

/// Anneau relié au UsageStore, pour la barre fermée.
struct ClosedQuotaRing: View {
    @ObservedObject private var store = UsageStore.shared
    var body: some View {
        QuotaRing(fraction: store.worstFraction)
            .opacity(store.states.values.contains(where: \.isStale) ? 0.55 : 1)
    }
}
