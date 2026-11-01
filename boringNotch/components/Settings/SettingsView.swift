//
//  SettingsView.swift
//  boringNotch
//
//  Réglages Notchy : barre latérale à icônes et une page par fonction.
//  Les pages vivent dans SettingsUI/ ; Hooks et Outils d'écran dans SettingsUI/Sections/.
//

import Defaults
import NotchyHooks
import ScreenToolsCore
import SwiftUI

struct SettingsView: View {
    /// NOTCHY_SETTINGS_TAB=about ouvre directement une page (captures et tests).
    @State private var selection: SettingsTab = ProcessInfo.processInfo.environment["NOTCHY_SETTINGS_TAB"].flatMap(SettingsTab.init(rawValue:)) ?? .general
    @StateObject private var hooks = HooksInstallController()
    @StateObject private var screenTools = ScreenToolsModule.shared

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(Array(SettingsTab.groups.enumerated()), id: \.offset) { _, group in
                    if let title = group.title {
                        Section(title) { rows(group.tabs) }
                    } else {
                        Section { rows(group.tabs) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 215, max: 250)
        } detail: {
            page
                .navigationTitle(selection.title)
        }
        .frame(minWidth: 760, minHeight: 540)
    }

    @ViewBuilder
    private func rows(_ tabs: [SettingsTab]) -> some View {
        ForEach(tabs) { tab in
            Label { Text(tab.title) } icon: { IconTile(symbol: tab.symbol, tint: tab.tint) }
                .padding(.vertical, 1)
                .tag(tab)
        }
    }

    @ViewBuilder
    private var page: some View {
        switch selection {
        case .general: GeneralPage()
        case .modules: ModulesPage()
        case .sessions:
            Form {
                PageHeader(tab: .sessions)
                Section {
                    ModuleToggleRow(symbol: SettingsTab.sessions.symbol, tint: SettingsTab.sessions.tint,
                                    title: "Activer les sessions", detail: "Liste des agents actifs dans la notch.",
                                    key: .moduleSessions)
                }
                HooksSection(controller: hooks)
            }
            .formStyle(.grouped)
        case .usage: UsagePage()
        case .depot: DepotPage()
        case .recorder: RecorderPage()
        case .capture: CapturePage()
        case .chat: ChatPage()
        case .screenTools:
            Form {
                PageHeader(tab: .screenTools)
                ScreenToolsSection(module: screenTools)
            }
            .formStyle(.grouped)
        case .recording: RecordingPage(screenTools: screenTools)
        case .about: AboutPage()
        }
    }
}
