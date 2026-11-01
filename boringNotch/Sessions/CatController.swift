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
    private var closedNotches: Set<ObjectIdentifier> = []

    private init() {}

    func start() { animator.start() }
    func stop() { animator.stop() }

    /// Une notch passe fermée (le chat est visible) ou ouverte / retirée (il ne l'est plus).
    func setClosed(_ closed: Bool, notch: AnyObject) {
        let id = ObjectIdentifier(notch)
        if closed { closedNotches.insert(id) } else { closedNotches.remove(id) }
        animator.setVisible(!closedNotches.isEmpty)
    }
}
