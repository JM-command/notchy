//
//  SettingsTab.swift
//  boringNotch
//
//  Les pages de la barre latérale des Réglages.
//

import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable, Hashable {
    case general, modules, sessions, usage, depot, recorder, capture, chat, screenTools, recording, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "Général"
        case .modules: return "Modules"
        case .sessions: return "Sessions et hooks"
        case .usage: return "Usage"
        case .depot: return "Dépôt"
        case .recorder: return "Enregistreur"
        case .capture: return "Capture"
        case .chat: return "Chat"
        case .screenTools: return "Outils d'écran"
        case .recording: return "Mode enregistrement"
        case .about: return "À propos"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Démarrage, affichage et comportement de la notch."
        case .modules: return "Active uniquement ce que tu utilises."
        case .sessions: return "Suis tes agents de code et réponds à leurs demandes depuis la notch."
        case .usage: return "Quotas et consommation de tes outils, en un coup d'œil."
        case .depot: return "Étagère temporaire : glisse un élément sur la notch, reprends-le plus tard."
        case .recorder: return "Enregistre l'écran en MP4 avec une bulle caméra, depuis la notch."
        case .capture: return "Capture de zone et lecture du texte (OCR), résultat dans la notch."
        case .chat: return "Le chat de la barre fermée court selon la charge du processeur."
        case .screenTools: return "Spotlight, zoom et dessin par raccourci clavier."
        case .recording: return "Masque la notch et le chat des captures et des enregistrements."
        case .about: return "Version, crédits et licence."
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .modules: return "square.grid.2x2.fill"
        case .sessions: return "terminal.fill"
        case .usage: return "gauge.with.dots.needle.67percent"
        case .depot: return "tray.full.fill"
        case .recorder: return "video.circle.fill"
        case .capture: return "viewfinder"
        case .chat: return "cat.fill"
        case .screenTools: return "scribble.variable"
        case .recording: return "record.circle.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: return Color(red: 0.43, green: 0.45, blue: 0.52)
        case .modules: return Color(red: 0.36, green: 0.40, blue: 0.95)
        case .sessions: return Color(red: 0.12, green: 0.14, blue: 0.20)
        case .usage: return Color(red: 0.98, green: 0.58, blue: 0.16)
        case .depot: return Color(red: 0.05, green: 0.65, blue: 0.80)
        case .recorder: return Color(red: 0.86, green: 0.20, blue: 0.24)
        case .capture: return Color(red: 0.90, green: 0.30, blue: 0.55)
        case .chat: return Color(red: 0.20, green: 0.74, blue: 0.52)
        case .screenTools: return Color(red: 0.55, green: 0.36, blue: 0.96)
        case .recording: return Color(red: 0.93, green: 0.27, blue: 0.30)
        case .about: return Color(red: 0.25, green: 0.60, blue: 0.98)
        }
    }

    /// Groupes de la barre latérale.
    static let groups: [(title: String?, tabs: [SettingsTab])] = [
        (nil, [.general, .modules]),
        ("Fonctions", [.sessions, .usage, .depot, .recorder, .capture, .chat, .screenTools, .recording]),
        (nil, [.about]),
    ]
}
