//
//  RecorderErrorText.swift
//  Notchy
//
//  Traduction des erreurs ScreenCaptureKit en messages lisibles. Logique pure, testable sans framework.
//

import Foundation

public enum RecorderErrorText {
    public static let screenCaptureDomain = "com.apple.ScreenCaptureKit.SCStreamErrorDomain"

    /// Guide affiché quand l'autorisation Enregistrement de l'écran manque ou n'est pas prise en compte.
    public static let permissionGuide = "Autorise Notchy dans Réglages Système > Confidentialité > Enregistrement de l'écran.\nSi c'est déjà coché, supprime l'entrée Notchy avec le « - », relance l'app, puis ré-autorise."

    public static let restartNeeded = "Un redémarrage de Notchy est nécessaire pour que l'autorisation soit prise en compte."

    /// Vrai si l'erreur signifie que l'autorisation Enregistrement de l'écran est refusée (-3801).
    public static func isScreenPermission(domain: String, code: Int) -> Bool {
        (domain == screenCaptureDomain || domain.contains("ScreenCaptureKit")) && code == -3801
    }

    public static func message(domain: String, code: Int, fallback: String) -> String {
        guard domain == screenCaptureDomain || domain.contains("ScreenCaptureKit") else { return fallback }
        switch code {
        case -3801: return permissionGuide
        case -3802: return "L'enregistrement n'a pas pu démarrer. Réessaie dans un instant."
        case -3803: return "Notchy n'a pas le droit de capturer l'écran (droits manquants dans l'app)."
        case -3804: return "La capture du son système a échoué. Désactive le son ou réessaie."
        case -3805, -3806: return "La connexion avec le service de capture a été coupée. Réessaie."
        default: return fallback
        }
    }
}
