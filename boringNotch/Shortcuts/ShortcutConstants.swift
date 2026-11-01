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
    static let recorderToggle = Self("recorderToggle", default: .init(.v, modifiers: [.option]))
    static let recorderGifToggle = Self("recorderGifToggle", default: .init(.g, modifiers: [.option]))
    static let screenSpotlight = Self("screenSpotlight", default: .init(.s, modifiers: [.option]))
    static let screenZoom = Self("screenZoom", default: .init(.z, modifiers: [.option]))
    static let screenDraw = Self("screenDraw", default: .init(.d, modifiers: [.option]))
    static let screenHighlight = Self("screenHighlight", default: .init(.h, modifiers: [.option]))
    static let captureArea = Self("captureArea", default: .init(.c, modifiers: [.option]))
    static let captureText = Self("captureText", default: .init(.o, modifiers: [.option]))
    static let captureScroll = Self("captureScroll", default: .init(.l, modifiers: [.option]))
    // Actifs seulement pendant une capture défilante (Entrée termine, Échap annule), sans réglage.
    static let scrollFinish = Self("scrollFinish", default: .init(.return))
    static let scrollCancel = Self("scrollCancel", default: .init(.escape))
    static let screenDeactivate = Self("screenDeactivate", default: .init(.x, modifiers: [.option]))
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
