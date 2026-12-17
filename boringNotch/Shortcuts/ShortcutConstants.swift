//
//  Constants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 16/08/2024.
//

import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    static let toggleNotchOpen = Self("toggleNotchOpen", default: .init(.i, modifiers: [.command, .shift]))
    static let toggleRecordingMode = Self("toggleRecordingMode", default: .init(.r, modifiers: [.option]))
    // Captures et enregistrement : mêmes touches que CleanShot (⇧⌘3 plein écran, ⇧⌘4 zone, ⇧⌘5 enregistrer).
    static let recorderToggle = Self("recorderToggle", default: .init(.five, modifiers: [.command, .shift]))
    static let recorderGifToggle = Self("recorderGifToggle", default: .init(.g, modifiers: [.option]))
    // Outils d'écran : mêmes touches que Presentify (Ctrl+lettre).
    static let screenSpotlight = Self("screenSpotlight", default: .init(.l, modifiers: [.control]))
    static let screenZoom = Self("screenZoom", default: .init(.z, modifiers: [.control]))
    static let screenDraw = Self("screenDraw", default: .init(.a, modifiers: [.control]))
    static let screenHighlight = Self("screenHighlight", default: .init(.s, modifiers: [.control]))
    static let captureFullscreen = Self("captureFullscreen", default: .init(.three, modifiers: [.command, .shift]))
    static let captureArea = Self("captureArea", default: .init(.four, modifiers: [.command, .shift]))
    static let captureText = Self("captureText", default: .init(.o, modifiers: [.option]))
    static let captureScroll = Self("captureScroll", default: .init(.l, modifiers: [.option]))
    // Actifs seulement pendant une capture défilante (Entrée termine, Échap annule), sans réglage.
    static let scrollFinish = Self("scrollFinish", default: .init(.return))
    static let scrollCancel = Self("scrollCancel", default: .init(.escape))
    /// Échap pendant une sélection de zone : raccourci global, sinon la touche part au terminal actif.
    static let captureCancel = Self("captureCancel", default: .init(.escape))
    static let screenDeactivate = Self("screenDeactivate", default: .init(.x, modifiers: [.control]))
}

/// Passage aux touches de CleanShot et Presentify : seuls les raccourcis jamais modifiés (encore sur Option+lettre) changent.
func migrateShortcutsToCleanShotPresentify() {
    let flag = "shortcutsMigratedCleanShotPresentify"
    guard !UserDefaults.standard.bool(forKey: flag) else { return }
    let old: [(KeyboardShortcuts.Name, KeyboardShortcuts.Key)] = [
        (.recorderToggle, .v), (.screenSpotlight, .s), (.screenZoom, .z), (.screenDraw, .d),
        (.screenHighlight, .h), (.captureArea, .c), (.screenDeactivate, .x)]
    for (name, key) in old where KeyboardShortcuts.getShortcut(for: name) == .init(key, modifiers: [.option]) {
        KeyboardShortcuts.setShortcut(name.defaultShortcut, for: name)
    }
    UserDefaults.standard.set(true, forKey: flag)
}

/// Anciens défauts (Ctrl+Option) : KeyboardShortcuts les écrit dans UserDefaults au premier lancement,
/// ils survivraient donc au changement de défaut. On ne remplace que les valeurs jamais modifiées par l'utilisateur.
func migrateShortcutsToOptionLetters() {
    let flag = "shortcutsMigratedOptionLetters"
    guard !UserDefaults.standard.bool(forKey: flag) else { return }
    let old: [(KeyboardShortcuts.Name, KeyboardShortcuts.Key)] = [
        (.toggleRecordingMode, .r), (.recorderToggle, .v), (.recorderGifToggle, .g), (.screenSpotlight, .s), (.screenZoom, .z),
        (.screenDraw, .d), (.screenHighlight, .h), (.captureArea, .four), (.captureText, .five), (.captureScroll, .six), (.screenDeactivate, .x)]
    for (name, key) in old where KeyboardShortcuts.getShortcut(for: name) == .init(key, modifiers: [.control, .option]) {
        KeyboardShortcuts.setShortcut(name.defaultShortcut, for: name)
    }
    UserDefaults.standard.set(true, forKey: flag)
}
