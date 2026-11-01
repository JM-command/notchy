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
    static let toggleRecordingMode = Self("toggleRecordingMode", default: .init(.r, modifiers: [.control, .option]))
    static let recorderToggle = Self("recorderToggle", default: .init(.v, modifiers: [.control, .option]))
    static let recorderGifToggle = Self("recorderGifToggle", default: .init(.g, modifiers: [.control, .option]))
    static let screenSpotlight = Self("screenSpotlight", default: .init(.s, modifiers: [.control, .option]))
    static let screenZoom = Self("screenZoom", default: .init(.z, modifiers: [.control, .option]))
    static let screenDraw = Self("screenDraw", default: .init(.d, modifiers: [.control, .option]))
    static let screenHighlight = Self("screenHighlight", default: .init(.h, modifiers: [.control, .option]))
    static let captureArea = Self("captureArea", default: .init(.four, modifiers: [.control, .option]))
    static let captureText = Self("captureText", default: .init(.five, modifiers: [.control, .option]))
    static let captureScroll = Self("captureScroll", default: .init(.six, modifiers: [.control, .option]))
    // Actifs seulement pendant une capture défilante (Entrée termine, Échap annule), sans réglage.
    static let scrollFinish = Self("scrollFinish", default: .init(.return))
    static let scrollCancel = Self("scrollCancel", default: .init(.escape))
    static let screenDeactivate = Self("screenDeactivate", default: .init(.x, modifiers: [.control, .option]))
}
