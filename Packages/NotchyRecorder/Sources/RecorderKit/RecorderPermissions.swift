//
//  RecorderPermissions.swift
//  Notchy
//
//  Permissions de l'enregistreur : écran, caméra, micro. Aucune demande tant que l'utilisateur
//  n'active pas la fonction concernée.
//

import AVFoundation
import CoreGraphics
import Foundation

public enum RecorderPermissions {
    public static var screenGranted: Bool { CGPreflightScreenCaptureAccess() }

    @discardableResult
    public static func requestScreen() -> Bool { CGRequestScreenCaptureAccess() }

    public static var cameraStatus: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .video) }
    public static var microphoneStatus: AVAuthorizationStatus { AVCaptureDevice.authorizationStatus(for: .audio) }

    public static func requestCamera() async -> Bool {
        switch cameraStatus {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    public static func requestMicrophone() async -> Bool {
        switch microphoneStatus {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }
}
