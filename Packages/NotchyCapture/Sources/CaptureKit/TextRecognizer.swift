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
}
