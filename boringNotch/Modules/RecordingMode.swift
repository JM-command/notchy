//
//  RecordingMode.swift
//  Notchy
//
//  Mode enregistrement : la notch et le chat disparaissent de la capture d'écran, les overlays
//  des outils d'écran restent visibles. Le raccourci global bascule le mode.
//

import AppKit
import Combine
import Foundation

@MainActor
final class RecordingMode: ObservableObject {
    static let shared = RecordingMode()

    @Published private(set) var isOn = false

    private init() {}

    func toggle() { set(!isOn) }

    func set(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        CatController.shared.animator.setRecording(on)
    }
}
