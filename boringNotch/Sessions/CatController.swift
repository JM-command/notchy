//
//  CatController.swift
//  Notchy
//
//  Un seul chat partagé par toutes les fenêtres de notch. Animé uniquement tant qu'une notch fermée est visible.
//

import Foundation
import NotchyCat

@MainActor
final class CatController {
    static let shared = CatController()

    let animator = CatAnimator()
    private var shownNotches: Set<ObjectIdentifier> = []

    private init() {}

    func start() { animator.start() }
    func stop() { animator.stop() }

    /// Une notch affiche le chat (barre fermée à gauche, en-tête ouvert à droite) ou a été retirée.
    func setShown(_ shown: Bool, notch: AnyObject) {
        let id = ObjectIdentifier(notch)
        if shown { shownNotches.insert(id) } else { shownNotches.remove(id) }
        animator.setVisible(!shownNotches.isEmpty)
    }
}
