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
import RecorderCore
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
        public var audioMode: AudioSourceMode
        /// Micro précis (nil : micro par défaut).
        public var microphoneID: String?
        /// Fenêtres de l'app courante à garder dans la vidéo (la bulle caméra).
        public var keepWindowNumbers: [Int]
        public var framesPerSecond = 30

        public init(displayID: CGDirectDisplayID, outputURL: URL, audioMode: AudioSourceMode, microphoneID: String? = nil, keepWindowNumbers: [Int]) {
            self.displayID = displayID
            self.outputURL = outputURL
            self.audioMode = audioMode
            self.microphoneID = microphoneID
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
    /// Mixage micro + son système en une seule piste AAC (sur `queue`).
    private var mixer: AudioMixer?
    private var audioOrigin = CMTime.invalid
    private static let audioRate = 48_000
    private static let audioChannels = 2
    private static let micSource = 0
    private static let systemSource = 1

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
        if config.audioMode.usesSystemAudio {
            sc.capturesAudio = true
            sc.excludesCurrentProcessAudio = true
            sc.sampleRate = Self.audioRate
            sc.channelCount = Self.audioChannels
        }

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
        var audioSources = Set<Int>()
        if config.audioMode.usesMicrophone { audioSources.insert(Self.micSource) }
        if config.audioMode.usesSystemAudio { audioSources.insert(Self.systemSource) }
        if !audioSources.isEmpty {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: Self.audioChannels,
                AVSampleRateKey: Self.audioRate,
                AVEncoderBitRateKey: 128_000,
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
            audioOrigin = .invalid
            mixer = audio == nil ? nil : AudioMixer(sources: audioSources, channels: Self.audioChannels)
        }

        let stream = SCStream(filter: filter, configuration: sc, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if config.audioMode.usesSystemAudio, audio != nil {
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        }
        self.stream = stream
        if config.audioMode.usesMicrophone, audio != nil { try startMicrophone(deviceID: config.microphoneID) }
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
            flushAudio(force: true)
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
            mixer = nil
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

    private func startMicrophone(deviceID: String?) throws {
        guard let device = deviceID.flatMap({ AVCaptureDevice(uniqueID: $0) }) ?? AVCaptureDevice.default(for: .audio) else { return }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Self.audioRate,
            AVNumberOfChannelsKey: Self.audioChannels,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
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
            audioOrigin = pts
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

    /// Pose les échantillons d'une source dans le mixeur, à leur position sur la ligne de temps vidéo.
    private func handleAudio(_ sample: CMSampleBuffer, source: Int) {
        guard !failed, sessionStarted, !paused, !resumePending, mixer != nil, audioOrigin.isValid else { return }
        let pts = CMTimeSubtract(CMSampleBufferGetPresentationTimeStamp(sample), timeOffset)
        let seconds = CMTimeGetSeconds(CMTimeSubtract(pts, audioOrigin))
        guard seconds > -0.05, let samples = Self.interleavedFloats(from: sample, channels: Self.audioChannels) else { return }
        let frame = max(0, Int((seconds * Double(Self.audioRate)).rounded()))
        mixer?.add(source: source, startFrame: frame, samples: samples)
        flushAudio(force: false)
    }

    private func flushAudio(force: Bool) {
        guard var current = mixer else { return }
        defer { mixer = current }
        guard let block = current.drain(force: force), writer?.status == .writing, let audio = audioInput,
              audio.isReadyForMoreMediaData,
              let buffer = Self.makeSampleBuffer(block.samples, startFrame: block.startFrame, origin: audioOrigin,
                                                 channels: Self.audioChannels, rate: Self.audioRate) else { return }
        audio.append(buffer)
    }

    /// Convertit un tampon audio (entrelacé ou non, Float32) en Float32 entrelacé à `channels` canaux.
    private static func interleavedFloats(from sample: CMSampleBuffer, channels: Int) -> [Float]? {
        guard let format = CMSampleBufferGetFormatDescription(sample),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              asbd.mFormatID == kAudioFormatLinearPCM, asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              asbd.mBitsPerChannel == 32 else { return nil }
        let frames = CMSampleBufferGetNumSamples(sample)
        guard frames > 0 else { return nil }
        var sizeNeeded = 0
        CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sample, bufferListSizeNeededOut: &sizeNeeded, bufferListOut: nil, bufferListSize: 0,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil)
        guard sizeNeeded > 0 else { return nil }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: sizeNeeded, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        let list = raw.bindMemory(to: AudioBufferList.self, capacity: 1)
        var block: CMBlockBuffer?
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sample, bufferListSizeNeededOut: nil, bufferListOut: list, bufferListSize: sizeNeeded,
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &block)
        guard status == noErr else { return nil }
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        let sourceChannels = Int(asbd.mChannelsPerFrame)
        let nonInterleaved = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        var out = [Float](repeating: 0, count: frames * channels)
        func value(_ frame: Int, _ channel: Int) -> Float {
            let c = min(channel, sourceChannels - 1)
            if nonInterleaved {
                guard c < buffers.count, let data = buffers[c].mData?.assumingMemoryBound(to: Float.self) else { return 0 }
                return data[frame]
            }
            guard let data = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return 0 }
            return data[frame * sourceChannels + c]
        }
        for f in 0..<frames {
            for c in 0..<channels { out[f * channels + c] = value(f, c) }
        }
        return out
    }

    private static func makeSampleBuffer(_ samples: [Float], startFrame: Int, origin: CMTime, channels: Int, rate: Int) -> CMSampleBuffer? {
        let frames = samples.count / channels
        guard frames > 0 else { return nil }
        var asbd = AudioStreamBasicDescription(
            mSampleRate: Float64(rate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: UInt32(4 * channels), mFramesPerPacket: 1, mBytesPerFrame: UInt32(4 * channels),
            mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0,
                                             magicCookie: nil, extensions: nil, formatDescriptionOut: &format) == noErr,
              let format else { return nil }
        let byteCount = samples.count * 4
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: byteCount, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: byteCount, flags: 0,
                                                 blockBufferOut: &block) == noErr, let block else { return nil }
        let copied = samples.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: byteCount) }
        guard copied == noErr else { return nil }
        let pts = CMTimeAdd(origin, CMTime(value: CMTimeValue(startFrame), timescale: CMTimeScale(rate)))
        var buffer: CMSampleBuffer?
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: frames,
            presentationTimeStamp: pts, packetDescriptions: nil, sampleBufferOut: &buffer) == noErr else { return nil }
        return buffer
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
        guard sampleBuffer.isValid else { return }
        switch type {
        case .screen: handleVideo(sampleBuffer)
        case .audio: handleAudio(sampleBuffer, source: Self.systemSource)
        default: break
        }
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { self.fail(error.localizedDescription) }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        handleAudio(sampleBuffer, source: Self.micSource)
    }
}
