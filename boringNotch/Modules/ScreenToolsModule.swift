//
//  ScreenToolsModule.swift
//  Notchy
//
//  Outils d'écran (spotlight, zoom, dessin) : contrôleur du package, réglages persistés
//  (JSON dans Defaults) et raccourcis globaux configurables (KeyboardShortcuts).
//

import Defaults
import Foundation
import KeyboardShortcuts
import ScreenTools
import ScreenToolsCore

@MainActor
final class ScreenToolsModule: ObservableObject {
    static let shared = ScreenToolsModule()

    private static let names: [(ScreenToolAction, KeyboardShortcuts.Name)] = [
        (.toggleSpotlight, .screenSpotlight),
        (.toggleZoom, .screenZoom),
        (.toggleDraw, .screenDraw),
        (.toggleHighlight, .screenHighlight),
        (.deactivate, .screenDeactivate),
    ]

    let controller: ScreenToolsController
    @Published var settings: ScreenToolsSettings {
        didSet {
            guard settings != oldValue else { return }
            controller.settings = settings
            persist()
        }
    }
    /// Actions dont le raccourci est vide, en conflit ou refusé par le système.
    @Published private(set) var unavailable: Set<ScreenToolAction> = []
    @Published private(set) var lastError: String?
    private var started = false

    private init() {
        var loaded = ScreenToolsSettings()
        if let data = Defaults[.screenToolsSettingsData],
           let decoded = try? JSONDecoder().decode(ScreenToolsSettings.self, from: data) {
            loaded = decoded.clamped()
        }
        settings = loaded
        controller = ScreenToolsController(settings: loaded)
        controller.onError = { [weak self] message in self?.lastError = message }
    }

    func start() {
        guard !started else { return }
        started = true
        // Les touches passent par KeyboardShortcuts, comme les captures : les raccourcis Carbon
        // du package ne se déclenchaient pas dans l'app (dessin, spotlight, zoom restaient muets).
        for (action, name) in Self.names {
            KeyboardShortcuts.onKeyDown(for: name) { [weak self] in
                Task { @MainActor in self?.controller.perform(action) }
            }
        }
        syncHotkeys()
    }

    func stop() {
        guard started else { return }
        started = false
        controller.deactivate()
        controller.removeHotkeys()
        Self.names.forEach { KeyboardShortcuts.removeHandler(for: $0.1) }
    }

    /// Reconstruit les raccourcis depuis KeyboardShortcuts. Un raccourci identique à un autre
    /// (outil ou mode enregistrement) est désactivé et signalé.
    func syncHotkeys() {
        guard started else { return }
        var bindings: [ScreenToolAction: Shortcut] = [:]
        var missing: Set<ScreenToolAction> = []
        for (action, name) in Self.names {
            guard let s = KeyboardShortcuts.getShortcut(for: name) else { missing.insert(action); continue }
            bindings[action] = Shortcut(keyCode: UInt32(s.carbonKeyCode), modifiers: UInt32(s.carbonModifiers))
        }
        if let rec = KeyboardShortcuts.getShortcut(for: .toggleRecordingMode) {
            let recording = Shortcut(keyCode: UInt32(rec.carbonKeyCode), modifiers: UInt32(rec.carbonModifiers))
            for (action, shortcut) in bindings where shortcut == recording {
                bindings[action] = nil
                missing.insert(action)
            }
        }
        // Désactive dans KeyboardShortcuts ceux qui doublonnent le mode enregistrement.
        for (action, name) in Self.names {
            if missing.contains(action) { KeyboardShortcuts.disable(name) } else { KeyboardShortcuts.enable(name) }
        }
        // Le contrôleur ne garde que son Échap de secours pendant le dessin.
        var config = settings.hotkeys
        config.bindings = [:]
        settings.hotkeys = config
        controller.installHotkeys()
        unavailable = missing
    }

    func shortcutName(for action: ScreenToolAction) -> KeyboardShortcuts.Name {
        Self.names.first { $0.0 == action }!.1
    }

    private func persist() {
        Defaults[.screenToolsSettingsData] = try? JSONEncoder().encode(settings)
    }
}
