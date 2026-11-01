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
    /// Source du son : aucun, micro, son de l'ordinateur ou les deux.
    public var audioMode: AudioSourceMode = .none
    /// Identifiants des périphériques choisis (nil : défaut du système). `cameraEnabled` faux = aucune caméra.
    public var cameraID: String?
    public var microphoneID: String?
    /// Dossier de sortie personnalisé (nil : ~/Movies/Notchy).
    public var customFolderPath: String?
    /// Réglages par défaut de l'export GIF.
    public var gifFPS: GifFPS = .fifteen
    public var gifWidth: GifWidth = .w720

    private enum LegacyKeys: String, CodingKey { case microphoneEnabled }

    public init() {}

    // Décodage tolérant : les réglages enregistrés avant l'export GIF n'ont pas ces clés.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cameraEnabled = try c.decodeIfPresent(Bool.self, forKey: .cameraEnabled) ?? cameraEnabled
        bubbleSize = try c.decodeIfPresent(BubbleSize.self, forKey: .bubbleSize) ?? bubbleSize
        mirror = try c.decodeIfPresent(Bool.self, forKey: .mirror) ?? mirror
        bubbleInVideo = try c.decodeIfPresent(Bool.self, forKey: .bubbleInVideo) ?? bubbleInVideo
        if let mode = try c.decodeIfPresent(AudioSourceMode.self, forKey: .audioMode) {
            audioMode = mode
        } else if try decoder.container(keyedBy: LegacyKeys.self).decodeIfPresent(Bool.self, forKey: .microphoneEnabled) == true {
            audioMode = .microphone
        }
        cameraID = try c.decodeIfPresent(String.self, forKey: .cameraID)
        microphoneID = try c.decodeIfPresent(String.self, forKey: .microphoneID)
        customFolderPath = try c.decodeIfPresent(String.self, forKey: .customFolderPath)
        gifFPS = try c.decodeIfPresent(GifFPS.self, forKey: .gifFPS) ?? gifFPS
        gifWidth = try c.decodeIfPresent(GifWidth.self, forKey: .gifWidth) ?? gifWidth
    }

    public func outputFolder(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        RecorderOutput.folder(custom: customFolderPath, home: home)
    }
}
