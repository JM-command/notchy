//
//  CameraBubble.swift
//  Notchy
//
//  Bulle caméra flottante : NSPanel rond déplaçable qui affiche l'aperçu d'une AVCaptureSession.
//  C'est une fenêtre normale (sharingType lecture seule) : ScreenCaptureKit la capture comme
//  n'importe quelle autre fenêtre quand elle n'est pas exclue du filtre.
//

import AppKit
import AVFoundation
import RecorderCore

@MainActor
public final class CameraBubble {
    public enum BubbleError: LocalizedError {
        case noCamera
        public var errorDescription: String? { "Aucune caméra disponible." }
    }

    private var panel: NSPanel?
    private var session: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var size: BubbleSize = .medium
    private var mirror = true

    public init() {}

    public var isVisible: Bool { panel?.isVisible ?? false }
    /// Numéro de fenêtre pour retrouver la bulle dans la liste SCWindow.
    public var windowNumber: Int? { panel.map { $0.windowNumber } }

    public func show(size: BubbleSize, mirror: Bool, on screen: NSScreen?, deviceID: String? = nil) throws {
        if isVisible { apply(size: size, mirror: mirror); return }
        guard let device = deviceID.flatMap({ AVCaptureDevice(uniqueID: $0) }) ?? AVCaptureDevice.default(for: .video)
                ?? AVCaptureDevice.default(.external, for: .video, position: .unspecified) else {
            throw BubbleError.noCamera
        }
        let session = AVCaptureSession()
        session.sessionPreset = .medium
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw BubbleError.noCamera }
        session.addInput(input)
        self.session = session

        let d = CGFloat(size.diameter)
        let view = NSView(frame: NSRect(x: 0, y: 0, width: d, height: d))
        view.wantsLayer = true
        view.layer?.cornerRadius = d / 2
        view.layer?.masksToBounds = true
        view.layer?.borderWidth = 3
        view.layer?.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor
        view.layer?.backgroundColor = NSColor.black.cgColor
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer?.addSublayer(preview)
        previewLayer = preview

        let target = screen ?? NSScreen.main
        let area = target?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let panel = NSPanel(contentRect: NSRect(x: area.minX + 32, y: area.minY + 32, width: d, height: d),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.sharingType = .readOnly
        self.panel = panel
        apply(size: size, mirror: mirror)
        panel.orderFrontRegardless()
        let session2 = session
        DispatchQueue.global(qos: .userInitiated).async { session2.startRunning() }
    }

    public func apply(size: BubbleSize, mirror: Bool) {
        self.size = size
        self.mirror = mirror
        if let connection = previewLayer?.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirror
        }
        guard let panel else { return }
        let d = CGFloat(size.diameter)
        guard abs(panel.frame.width - d) > 0.5 else { return }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        panel.setFrame(NSRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d), display: true)
        panel.contentView?.layer?.cornerRadius = d / 2
    }

    public func hide() {
        let running = session
        session = nil
        if let running { DispatchQueue.global(qos: .userInitiated).async { running.stopRunning() } }
        previewLayer = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}
