//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    let id = UUID()
    let label: String
    let icon: String
    let view: NotchViews
}

let allTabs = [
    TabModel(label: "Sessions", icon: "terminal.fill", view: .sessions),
    TabModel(label: "Usage", icon: "gauge.with.dots.needle.50percent", view: .usage),
    TabModel(label: "Dépôt", icon: "tray.full.fill", view: .depot),
    TabModel(label: "Enregistreur", icon: "record.circle.fill", view: .recorder),
    TabModel(label: "Capture", icon: "viewfinder", view: .capture),
    TabModel(label: "Chat", icon: "cat.fill", view: .chat)
]

/// Onglets des modules actifs.
@MainActor func enabledTabs() -> [TabModel] {
    allTabs.filter { tab in
        switch tab.view {
        case .sessions: return Defaults[.moduleSessions]
        case .usage: return Defaults[.moduleUsage]
        case .depot: return Defaults[.moduleDepot]
        case .recorder: return Defaults[.moduleRecorder]
        case .capture: return Defaults[.moduleCapture]
        case .chat: return Defaults[.moduleChat]
        }
    }
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Namespace var animation
    @Default(.moduleSessions) private var sessionsEnabled
    @Default(.moduleUsage) private var usageEnabled
    @Default(.moduleDepot) private var depotEnabled
    var body: some View {
        HStack(spacing: 0) {
            // Capture et Chat vivent à droite du header (BoringHeader), pas dans la barre.
            ForEach(enabledTabs().filter { $0.view != .capture && $0.view != .chat }) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view) {
                        withAnimation(.smooth) {
                            coordinator.currentView = tab.view
                        }
                    }
                    .frame(height: 26)
                    .foregroundStyle(tab.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if tab.view == coordinator.currentView {
                            Capsule()
                                .fill(Color(nsColor: .secondarySystemFill))
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
            }
        }
        .clipShape(Capsule())
    }
}

/// Écran vide en attendant l'implémentation du module.
struct ModulePlaceholderView: View {
    let title: String

    var body: some View {
        Text("\(title) : bientôt")
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
