//
//  SettingsPages.swift
//  boringNotch
//
//  Pages simples des Réglages. Hooks et Outils d'écran vivent dans Sections/.
//

import AppKit
import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import ScreenToolsCore
import SwiftUI

struct GeneralPage: View {
    @Default(.openNotchOnHover) private var openNotchOnHover
    @Default(.minimumHoverDuration) private var minimumHoverDuration

    var body: some View {
        Form {
            PageHeader(tab: .general)
            Section {
                Defaults.Toggle("Afficher l'island", key: .islandEnabled)
            } footer: {
                HelpText("Coupée, la notch disparaît et les demandes de Claude Code et Codex restent dans le terminal. Captures, enregistreur et outils d'écran continuent de marcher.")
            }
            Section("Démarrage") {
                LaunchAtLogin.Toggle("Lancer Notchy à l'ouverture de session")
                Defaults.Toggle("Afficher l'icône dans la barre de menu", key: .menubarIcon)
                Defaults.Toggle("Afficher sur tous les écrans", key: .showOnAllDisplays)
            }
            Section("Comportement") {
                Defaults.Toggle("Ouvrir la notch au survol", key: .openNotchOnHover)
                if openNotchOnHover {
                    LabeledContent("Délai de survol") {
                        HStack {
                            Slider(value: $minimumHoverDuration, in: 0...1, step: 0.1).frame(width: 160)
                            Text("\(minimumHoverDuration, specifier: "%.1f") s")
                                .monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                Defaults.Toggle("Retour haptique", key: .enableHaptics)
            }
            Section("Apparence") {
                Defaults.Toggle("Ombre sous la notch", key: .enableShadow)
            }
        }
        .formStyle(.grouped)
    }
}

struct ModulesPage: View {
    var body: some View {
        Form {
            PageHeader(tab: .modules)
            Section {
                ModuleToggleRow(symbol: SettingsTab.sessions.symbol, tint: SettingsTab.sessions.tint,
                                title: "Sessions Claude Code et Codex", detail: "Liste des agents actifs, permissions et questions.",
                                key: .moduleSessions)
                ModuleToggleRow(symbol: SettingsTab.usage.symbol, tint: SettingsTab.usage.tint,
                                title: "Usage et quotas", detail: "Onglet Usage et anneau de quota.",
                                key: .moduleUsage)
                ModuleToggleRow(symbol: SettingsTab.depot.symbol, tint: SettingsTab.depot.tint,
                                title: "Dépôt de fichiers", detail: "Étagère temporaire : fichiers, images et texte.",
                                key: .moduleDepot)
                ModuleToggleRow(symbol: SettingsTab.recorder.symbol, tint: SettingsTab.recorder.tint,
                                title: "Enregistreur d'écran", detail: "Écran en MP4 avec bulle caméra, minuteur dans la notch.",
                                key: .moduleRecorder)
                ModuleToggleRow(symbol: SettingsTab.capture.symbol, tint: SettingsTab.capture.tint,
                                title: "Capture d'écran", detail: "Capture de zone et lecture du texte (OCR).",
                                key: .moduleCapture)
                ModuleToggleRow(symbol: SettingsTab.chat.symbol, tint: SettingsTab.chat.tint,
                                title: "Chat et moniteur système", detail: "Chat animé selon le processeur, onglet Chat avec cœurs, mémoire et processus.",
                                key: .moduleChat)
                ModuleToggleRow(symbol: SettingsTab.screenTools.symbol, tint: SettingsTab.screenTools.tint,
                                title: "Outils d'écran", detail: "Spotlight, zoom, dessin.",
                                key: .moduleScreenTools)
            } footer: {
                HelpText("Un module désactivé disparaît de la notch et libère ses ressources.")
            }
        }
        .formStyle(.grouped)
    }
}

struct UsagePage: View {
    var body: some View {
        Form {
            PageHeader(tab: .usage)
            Section {
                ModuleToggleRow(symbol: SettingsTab.usage.symbol, tint: SettingsTab.usage.tint,
                                title: "Activer l'usage et les quotas", detail: "Affiche l'onglet Usage dans la notch ouverte.",
                                key: .moduleUsage)
            }
            Section("Source des données") {
                LabeledContent("Moteur", value: "Agent Burn")
                HelpText("Les chiffres sont lus localement. Rien n'est envoyé sur le réseau par Notchy.")
            }
        }
        .formStyle(.grouped)
    }
}

struct ChatPage: View {
    var body: some View {
        Form {
            PageHeader(tab: .chat)
            Section {
                ModuleToggleRow(symbol: SettingsTab.chat.symbol, tint: SettingsTab.chat.tint,
                                title: "Chat dans la notch", detail: "Il se repose à faible charge et galope quand le processeur chauffe.",
                                key: .moduleChat)
            }
        }
        .formStyle(.grouped)
    }
}

struct RecordingPage: View {
    @ObservedObject var screenTools: ScreenToolsModule
    @ObservedObject private var recording = RecordingMode.shared

    var body: some View {
        Form {
            PageHeader(tab: .recording)
            Section {
                Toggle("Mode enregistrement actif", isOn: Binding(get: { recording.isOn }, set: { recording.set($0) }))
                KeyboardShortcuts.Recorder("Raccourci", name: .toggleRecordingMode) { _ in screenTools.syncHotkeys() }
            } footer: {
                HelpText("La notch et le chat disparaissent de la capture d'écran. Les overlays des outils d'écran restent visibles.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AboutPage: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 84, height: 84)
                    Text("Notchy").font(.title.weight(.semibold))
                    Text("Version \(version)").font(.callout).foregroundStyle(.secondary)
                    Text("Sessions, quotas, chat et outils d'écran dans la notch du Mac.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section("Auteur et liens") {
                LabeledContent("Auteur") {
                    Link("Jaime André", destination: URL(string: "https://github.com/JM-command")!)
                }
                LabeledContent("Code source") {
                    Link("github.com/JM-command/notchy", destination: URL(string: "https://github.com/JM-command/notchy")!)
                }
                LabeledContent("Site") {
                    Link("notchy.irixiagroup.ch", destination: URL(string: "https://notchy.irixiagroup.ch")!)
                }
            }
            Section("Vie privée") {
                HelpText("Aucune donnée n'est envoyée. Sessions, quotas, captures, enregistrements et fichiers du Dépôt restent sur ton Mac.")
            }
            Section("Crédits") {
                CreditRow(name: "Boring Notch", role: "Socle de l'app, fenêtre et animations de la notch", license: "GPL-3.0",
                          url: "https://github.com/TheBoredTeam/boring.notch")
                CreditRow(name: "Ping Island", role: "Inspiration des sessions et des hooks", license: "Apache 2.0")
                CreditRow(name: "Agent Burn", role: "Lecture des quotas et de l'usage (CLI embarquée)", license: "MIT")
                CreditRow(name: "macshot", role: "Base du module Capture", license: "GPL-3.0")
                HelpText("Idées seulement, sans code repris : RunCat, Presentify, CleanShot X, Tella. Analyses de référence réalisées avec REA.")
            }
            Section("Licence") {
                HelpText("Notchy est un logiciel libre et open source dérivé de Boring Notch, distribué sous licence GNU GPL v3. Tu peux l'étudier, le modifier et le redistribuer selon les termes de cette licence.")
                Link("Lire la licence GPL-3.0", destination: URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!)
            }
        }
        .formStyle(.grouped)
    }
}

private struct CreditRow: View {
    let name: String
    let role: String
    let license: String
    var url: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                Text(role).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(license)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Capsule().fill(.quaternary))
            if let url, let link = URL(string: url) {
                Link(destination: link) { Image(systemName: "arrow.up.right.square") }
                    .help(url)
            }
        }
    }
}
