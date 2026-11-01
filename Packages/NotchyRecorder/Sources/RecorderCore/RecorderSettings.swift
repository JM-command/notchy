//
//  RecorderSettings.swift
//  Notchy
//
//  Réglages de l'enregistreur : bulle caméra, micro, dossier de sortie.
//

import Foundation

public enum BubbleSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case small, medium, large

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .small: return "S"
        case .medium: return "M"
        case .large: return "L"
        }
    }
    /// Diamètre en points.
    public var diameter: Double {
        switch self {
        case .small: return 120
        case .medium: return 180
        case .large: return 260
        }
    }
}

public struct RecorderSettings: Codable, Equatable, Sendable {
    public var cameraEnabled = true
    public var bubbleSize: BubbleSize = .medium
    public var mirror = true
    /// La bulle apparaît dans la vidéo. Sinon elle est exclue du flux.
    public var bubbleInVideo = true
    public var microphoneEnabled = false
    /// Dossier de sortie personnalisé (nil : ~/Movies/Notchy).
    public var customFolderPath: String?

    public init() {}

    public func outputFolder(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        RecorderOutput.folder(custom: customFolderPath, home: home)
    }
}
