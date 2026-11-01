//
//  ScreenRecorder.swift
//  Notchy
//
//  Moteur d'enregistrement : SCStream (écran) vers AVAssetWriter (H.264 + AAC en MP4).
//  Micro via AVCaptureSession pour rester compatible macOS 14. Pause : les échantillons sont
//  ignorés puis la ligne de temps est recalée à la reprise. Code ScreenCaptureKit standard
//  Apple, écrit pour Notchy.
//

import AVFoundation
import CoreMedia
import Foundation
import ScreenCaptureKit

public final class ScreenRecorder: NSObject, @unchecked Sendable {
    public enum RecorderError: LocalizedError {
        case noDisplay
        case writerFailed(String)
        case notRecording

        public var errorDescription: String? {
            switch self {
            case .noDisplay: return "Écran introuvable."
            case .writerFailed(let m): return "Écriture impossible : \(m)"
            case .notRecording: return "Aucun enregistrement en cours."
            }
        }
    }

    public struct Config: Sendable {
        public var displayID: CGDirectDisplayID
        public var outputURL: URL
        public var microphone: Bool
        /// Fenêtres de l'app courante à garder dans la vidéo (la bulle caméra).
        public var keepWindowNumbers: [Int]
        public var framesPerSecond = 30

        public init(displayID: CGDirectDisplayID, outputURL: URL, microphone: Bool, keepWindowNumbers: [Int]) {
            self.displayID = displayID
            self.outputURL = outputURL
            self.microphone = microphone
            self.keepWindowNumbers = keepWindowNumbers
        }
    }

    /// Erreur survenue en cours d'enregistrement (flux coupé, disque plein...).
    public var onFailure: (@Sendable (String) -> Void)?

    private let queue = DispatchQueue(label: "ch.irixia.notchy.recorder", qos: .userInitiated)
    private var stream: SCStream?
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var micSession: AVCaptureSession?
    private var config: Config?
    private var filterTimer: DispatchSourceTimer?

    // Accès sur `queue` uniquement.
    private var sessionStarted = false
    private var paused = false
    private var resumePending = false
    private var timeOffset = CMTime.zero
    private var lastVideoPTS = CMTime.invalid
    private var failed = false

    public func start(_ config: Config) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == config.displayID }) ?? content.displays.first else {
            throw RecorderError.noDisplay
        }
        let filter = SCContentFilter(display: display, excludingWindows: Self.windowsToExclude(in: content, keeping: config.keepWindowNumbers))

        let scale = max(1, CGFloat(filter.pointPixelScale))
        var width = Int(CGFloat(display.width) * scale)
        var height = Int(CGFloat(display.height) * scale)
        let longEdge = max(width, height)
        if longEdge > 3840 {
            let ratio = 3840 / CGFloat(longEdge)
            width = Int(CGFloat(width) * ratio)
            height = Int(CGFloat(height) * ratio)
        }
        width -= width % 2
        height -= height % 2

        let sc = SCStreamConfiguration()
        sc.width = width
        sc.height = height
        sc.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(config.framesPerSecond))
        sc.pixelFormat = kCVPixelFormatType_32BGRA
        sc.showsCursor = true
        sc.queueDepth = 6

        try FileManager.default.createDirectory(at: config.outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let writer = try AVAssetWriter(outputURL: config.outputURL, fileType: .mp4)
        let bitrate = max(4_000_000, min(24_000_000, width * height * 4))
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: config.framesPerSecond,
            ],
        ])
        video.expectsMediaDataInRealTime = true
        guard writer.canAdd(video) else { throw RecorderError.writerFailed("flux vidéo refusé") }
        writer.add(video)

        var audio: AVAssetWriterInput?
        if config.microphone {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 1,
                AVSampleRateKey: 44_100,
                AVEncoderBitRateKey: 96_000,
            ])
            input.expectsMediaDataInRealTime = true
            if writer.canAdd(input) { writer.add(input); audio = input }
        }
        guard writer.startWriting() else {
            throw RecorderError.writerFailed(writer.error?.localizedDescription ?? "inconnue")
        }

        queue.sync {
            self.writer = writer
            self.videoInput = video
            self.audioInput = audio
            self.config = config
            sessionStarted = false
            paused = false
            resumePending = false
            timeOffset = .zero
            lastVideoPTS = .invalid
            failed = false
        }

        let stream = SCStream(filter: filter, configuration: sc, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        self.stream = stream
        if config.microphone, audio != nil { try startMicrophone() }
        try await stream.startCapture()
        startFilterRefresh(display: display)
    }

    public func pause() {
        queue.sync {
            guard sessionStarted, !paused else { return }
            paused = true
        }
    }

    public func resume() {
        queue.sync {
            guard paused else { return }
            paused = false
            resumePending = true
        }
    }

    public func stop() async throws -> URL {
        guard let stream, let config else { throw RecorderError.notRecording }
        filterTimer?.cancel()
        filterTimer = nil
        micSession?.stopRunning()
        micSession = nil
        try? await stream.stopCapture()
        self.stream = nil

        let (writer, started): (AVAssetWriter?, Bool) = queue.sync {
            videoInput?.markAsFinished()
            audioInput?.markAsFinished()
            return (self.writer, sessionStarted)
        }
        guard let writer else { throw RecorderError.notRecording }
        guard started else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: config.outputURL)
            cleanup()
            throw RecorderError.writerFailed("aucune image reçue")
        }
        await writer.finishWriting()
        let status = writer.status
        let message = writer.error?.localizedDescription
        cleanup()
        guard status == .completed else { throw RecorderError.writerFailed(message ?? "inconnue") }
        return config.outputURL
    }

    /// Abandon sans fichier (annulation ou erreur).
    public func cancel() async {
        filterTimer?.cancel()
        filterTimer = nil
        micSession?.stopRunning()
        micSession = nil
        try? await stream?.stopCapture()
        stream = nil
        queue.sync { writer?.cancelWriting() }
        if let url = config?.outputURL { try? FileManager.default.removeItem(at: url) }
        cleanup()
    }

    private func cleanup() {
        queue.sync {
            writer = nil
            videoInput = nil
            audioInput = nil
        }
        config = nil
    }

    // MARK: Filtre

    private static func windowsToExclude(in content: SCShareableContent, keeping: [Int]) -> [SCWindow] {
        let own = Bundle.main.bundleIdentifier
        return content.windows.filter { window in
            window.owningApplication?.bundleIdentifier == own && !keeping.contains(Int(window.windowID))
        }
    }

    /// Les fenêtres Notchy ouvertes après le départ (Réglages...) sont exclues à leur tour.
    private func startFilterRefresh(display: SCDisplay) {
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in
            guard let self, let stream = self.stream, let keep = self.config?.keepWindowNumbers else { return }
            Task {
                guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else { return }
                let filter = SCContentFilter(display: display, excludingWindows: Self.windowsToExclude(in: content, keeping: keep))
                try? await stream.updateContentFilter(filter)
            }
        }
        timer.resume()
        filterTimer = timer
    }

    // MARK: Micro

    private func startMicrophone() throws {
        guard let device = AVCaptureDevice.default(for: .audio) else { return }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        micSession = session
        DispatchQueue.global(qos: .userInitiated).async { session.startRunning() }
    }

    // MARK: Échantillons (sur `queue`)

    private func handleVideo(_ sample: CMSampleBuffer) {
        guard !failed, let writer, let video = videoInput, writer.status == .writing else { return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              CMSampleBufferGetImageBuffer(sample) != nil else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sample)
        if paused { return }
        if !sessionStarted {
            writer.startSession(atSourceTime: pts)
            sessionStarted = true
        }
        if resumePending {
            // Recale : la première image après la pause suit la dernière écrite à un intervalle d'image.
            let frame = CMTime(value: 1, timescale: CMTimeScale(config?.framesPerSecond ?? 30))
            if lastVideoPTS.isValid { timeOffset = CMTimeSubtract(pts, CMTimeAdd(lastVideoPTS, frame)) }
            resumePending = false
        }
        guard video.isReadyForMoreMediaData else { return }
        let adjusted = CMTimeSubtract(pts, timeOffset)
        guard let shifted = retime(sample, to: adjusted) else { return }
        if video.append(shifted) {
            lastVideoPTS = adjusted
        } else {
            fail(writer.error?.localizedDescription ?? "écriture vidéo refusée")
        }
    }

    private func handleAudio(_ sample: CMSampleBuffer) {
        guard !failed, sessionStarted, !paused, !resumePending, let writer, let audio = audioInput,
              writer.status == .writing, audio.isReadyForMoreMediaData else { return }
        let pts = CMTimeSubtract(CMSampleBufferGetPresentationTimeStamp(sample), timeOffset)
        if lastVideoPTS.isValid, CMTimeCompare(pts, .zero) < 0 { return }
        guard let shifted = retime(sample, to: pts) else { return }
        audio.append(shifted)
    }

    private func retime(_ sample: CMSampleBuffer, to time: CMTime) -> CMSampleBuffer? {
        var timing = CMSampleTimingInfo(duration: CMSampleBufferGetDuration(sample), presentationTimeStamp: time, decodeTimeStamp: .invalid)
        var copy: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: sample, sampleTimingEntryCount: 1,
                                              sampleTimingArray: &timing, sampleBufferOut: &copy)
        return copy
    }

    private func fail(_ message: String) {
        guard !failed else { return }
        failed = true
        onFailure?(message)
    }
}

extension ScreenRecorder: SCStreamOutput, SCStreamDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid else { return }
        handleVideo(sampleBuffer)
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { self.fail(error.localizedDescription) }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        handleAudio(sampleBuffer)
    }
}
