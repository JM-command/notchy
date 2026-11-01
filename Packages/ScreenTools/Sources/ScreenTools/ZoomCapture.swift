import AppKit
import ScreenCaptureKit
import CoreMedia
import IOSurface

/// Flux ScreenCaptureKit d'un écran entier, sans les fenêtres de l'app (le zoom ne se voit pas lui-même).
@MainActor
final class ZoomCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    enum CaptureError: Error { case noDisplay }

    private var stream: SCStream?
    private var wanted = false
    private let displayID: UInt32
    private let pixelSize: CGSize
    private let fps: Int
    private let onFrame: @Sendable (IOSurface) -> Void
    private let queue = DispatchQueue(label: "screen-tools.zoom-capture", qos: .userInteractive)

    init(displayID: UInt32, pixelSize: CGSize, fps: Int, onFrame: @escaping @Sendable (IOSurface) -> Void) {
        self.displayID = displayID; self.pixelSize = pixelSize; self.fps = fps; self.onFrame = onFrame
    }

    var isRunning: Bool { wanted }

    func start() async throws {
        guard !wanted else { return }
        wanted = true
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard wanted else { return }
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            wanted = false; throw CaptureError.noDisplay
        }
        let pid = ProcessInfo.processInfo.processIdentifier
        let apps = content.applications.filter { $0.processID == pid }
        let filter: SCContentFilter
        if apps.isEmpty {
            // Repli : exclure les fenêtres connues de l'app.
            let own = content.windows.filter { $0.owningApplication?.processID == pid }
            filter = SCContentFilter(display: display, excludingWindows: own)
        } else {
            filter = SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: [])
        }
        let config = SCStreamConfiguration()
        config.width = Int(pixelSize.width)
        config.height = Int(pixelSize.height)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.queueDepth = 3
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(1, fps)))
        config.showsCursor = false  // le vrai curseur reste affiché, sinon il apparaît en double dans la loupe
        config.capturesAudio = false

        let s = SCStream(filter: filter, configuration: config, delegate: self)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await s.startCapture()
        if wanted { stream = s } else { try? await s.stopCapture() }
    }

    func stop() async {
        wanted = false
        guard let s = stream else { return }
        stream = nil
        try? await s.stopCapture()
    }

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pb = CMSampleBufferGetImageBuffer(sampleBuffer),
              let surface = CVPixelBufferGetIOSurface(pb)?.takeUnretainedValue()
        else { return }
        onFrame(surface)
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        fputs("screen-tools: flux de zoom arrêté: \(error.localizedDescription)\n", stderr)
    }
}
