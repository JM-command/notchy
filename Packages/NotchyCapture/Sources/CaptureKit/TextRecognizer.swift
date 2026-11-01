//
//  TextRecognizer.swift
//  Notchy
//
//  OCR Vision avec délai maximal. Approche inspirée de macshot (GPL-3.0, sw33tLie) : le premier appel
//  `.accurate` peut rester bloqué (issue #482), on abandonne puis on retente en `.fast`.
//

import CaptureCore
import CoreGraphics
import Foundation
@preconcurrency import Vision

public enum TextRecognizer {
    public enum Failure: Error, Equatable { case timedOut, noText }

    /// Texte reconnu, ou une erreur. Ne bloque jamais plus de `accurateTimeout + fastTimeout`.
    public static func recognize(
        _ image: CGImage, accurateTimeout: Double = 8, fastTimeout: Double = 4
    ) async throws -> String {
        let attempts: [(VNRequestTextRecognitionLevel, Double)] = [(.accurate, accurateTimeout), (.fast, fastTimeout)]
        for (level, seconds) in attempts {
            do {
                let lines = try await CaptureTimeout.run(seconds: seconds) { run(image, level: level) }
                let text = OCRText.join(lines)
                if text.isEmpty { throw Failure.noText }
                return text
            } catch CaptureTimeoutError.timedOut {
                continue
            }
        }
        throw Failure.timedOut
    }

    private static func run(_ image: CGImage, level: VNRequestTextRecognitionLevel) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.usesLanguageCorrection = level == .accurate
        request.automaticallyDetectsLanguage = true
        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        } catch {
            return []
        }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    // MARK: - Données sensibles

    public struct SensitiveRegion: Equatable, Sendable {
        public let kind: PIIKind
        /// Pixels de l'image, origine en haut à gauche.
        public let rect: CGRect
    }

    /// Zones de l'image qui contiennent un e-mail, un téléphone, un IBAN ou une clé.
    /// Même stratégie de délai que `recognize`. Renvoie une liste vide si rien n'est trouvé.
    public static func findSensitive(
        in image: CGImage, kinds: Set<PIIKind> = Set(PIIKind.allCases),
        accurateTimeout: Double = 8, fastTimeout: Double = 4
    ) async throws -> [SensitiveRegion] {
        let attempts: [(VNRequestTextRecognitionLevel, Double)] = [(.accurate, accurateTimeout), (.fast, fastTimeout)]
        for (level, seconds) in attempts {
            do {
                return try await CaptureTimeout.run(seconds: seconds) { regions(in: image, level: level, kinds: kinds) }
            } catch CaptureTimeoutError.timedOut {
                continue
            }
        }
        throw Failure.timedOut
    }

    private static func regions(in image: CGImage, level: VNRequestTextRecognitionLevel, kinds: Set<PIIKind>) -> [SensitiveRegion] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        // Pas de correction de langue : elle réécrit les adresses et les clés.
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        } catch {
            return []
        }
        var out: [SensitiveRegion] = []
        for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            for match in PIIDetector.detect(in: candidate.string, kinds: kinds) {
                let box = (try? candidate.boundingBox(for: match.range))?.boundingBox ?? observation.boundingBox
                out.append(SensitiveRegion(kind: match.kind, rect: MaskGeometry.pixelRect(
                    fromNormalized: box, imageWidth: image.width, imageHeight: image.height)))
            }
        }
        return out
    }
}
