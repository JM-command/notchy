//
//  SettingsComponents.swift
//  boringNotch
//
//  Briques visuelles communes des Réglages Notchy : pastille d'icône, en-tête de page, ligne de module.
//

import Defaults
import SwiftUI

/// Pastille d'icône façon Réglages Système : carré arrondi coloré, symbole blanc.
struct IconTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 24

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
            .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.72)], startPoint: .top, endPoint: .bottom))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
            )
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .frame(width: size, height: size)
    }
}

/// En-tête de page : grande pastille, titre et phrase d'explication, sans fond de carte.
struct PageHeader: View {
    let tab: SettingsTab

    var body: some View {
        Section {
            HStack(alignment: .center, spacing: 14) {
                IconTile(symbol: tab.symbol, tint: tab.tint, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tab.title).font(.title2.weight(.semibold))
                    Text(tab.subtitle).font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            .listRowBackground(Color.clear)
        }
    }
}

/// Interrupteur de module avec pastille et description.
struct ModuleToggleRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    let key: Defaults.Key<Bool>

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Defaults.Toggle(key: key) { EmptyView() }
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.vertical, 2)
    }
}

/// Texte d'aide discret sous un contrôle.
struct HelpText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
