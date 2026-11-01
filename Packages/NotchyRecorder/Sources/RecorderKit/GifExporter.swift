//
//  GifExporter.swift
//  Notchy
//
//  Export d'un MP4 en GIF animé avec ImageIO (aucune dépendance). Les images sont extraites
//  une à une et écrites au fil de l'eau : la mémoire reste bornée. Boucle infinie.
//

import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import RecorderCore
import UniformTypeIdentifiers

public struct GifExportResult: Equatable, Sendable {
    public let url: URL
    public let frames: Int
    public let bytes: Int64
    public let width: Int
    public let height: Int
}

public enum GifExporter {
    public enum ExportError: LocalizedError {
        case noVideo, destinationFailed, frameFailed, finalizeFailed

        public var errorDescription: String? {
            switch self {
            case .noVideo: return "Vidéo illisible."
            case .destinationFailed: return "Impossible de créer le GIF."
            case .frameFailed: return "Aucune image extraite de la vidéo."
            case .finalizeFailed: return "Écriture du GIF impossible."
            }
        }
    }

    /// `progress` reçoit 0...1. Annulable via Task.cancel (le fichier partiel est retiré).
    public static func export(source: URL, destination: URL, fps: GifFPS, maxWidth: GifWidth,
                              progress: @escaping @Sendable (Double) -> Void) async throws -> GifExportResult {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration).seconds
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideo }
        let natural = try await track.load(.naturalSize)
        let plan = GifPlan(duration: duration, sourceWidth: Double(natural.width), sourceHeight: Double(natural.height),
                           fps: fps, maxWidth: maxWidth)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: plan.width, height: plan.height)
        generator.requestedTimeToleranceBefore = CMTime(seconds: plan.delay / 2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: plan.delay / 2, preferredTimescale: 600)

        try? FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, UTType.gif.identifier as CFString, plan.frameCount, nil) else {
            throw ExportError.destinationFailed
        }
        CGImageDestinationSetProperties(dest, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        let frameProps = [kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: plan.delay,
            kCGImagePropertyGIFUnclampedDelayTime: plan.delay,
        ]] as CFDictionary

        let cmTimes = plan.times.map { CMTime(seconds: $0, preferredTimescale: 600) }
        var written = 0
        var last: CGImage?
        do {
            for await result in generator.images(for: cmTimes) {
                try Task.checkCancellation()
                // Une image manquante est remplacée par la précédente pour garder le compte exact.
                if let image = try? result.image { last = image }
                guard let image = last else { throw ExportError.frameFailed }
                CGImageDestinationAddImage(dest, image, frameProps)
                written += 1
                progress(GifPlan.progress(done: written, total: plan.frameCount))
            }
            try Task.checkCancellation()
            guard written == plan.frameCount else { throw ExportError.frameFailed }
            guard CGImageDestinationFinalize(dest) else { throw ExportError.finalizeFailed }
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
        let bytes = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0
        return GifExportResult(url: destination, frames: written, bytes: Int64(bytes), width: plan.width, height: plan.height)
    }
}
