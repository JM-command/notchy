//
//  ScreenGrabber.swift
//  Notchy
//
//  Capture d'une zone d'écran avec ScreenCaptureKit, sans les fenêtres de Notchy.
//

import AppKit
import CaptureCore
import ScreenCaptureKit

public enum ScreenGrabber {
    public enum Failure: LocalizedError {
        case permissionDenied, noDisplay
        public var errorDescription: String? {
            switch self {
            case .permissionDenied: return "Autorise Notchy dans Réglages Système > Confidentialité > Enregistrement de l'écran."
            case .noDisplay: return "Écran introuvable."
            }
        }
    }

    public static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    /// `viewRect` : coordonnées de l'écran, origine en bas à gauche (AppKit).
    @MainActor
    public static func grab(viewRect: CGRect, on screen: NSScreen) async throws -> CGImage {
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            throw Failure.permissionDenied
        }
        let displayID = screen.displayID
        let scale = screen.backingScaleFactor
        let displayRect = SelectionGeometry.displayRect(fromViewRect: viewRect, screenHeight: screen.frame.height)
        return try await grab(displayID: displayID, displayRect: displayRect, scale: scale)
    }

    /// `displayRect` : points, origine en haut à gauche de l'affichage.
    public static func grab(displayID: UInt32, displayRect: CGRect, scale: CGFloat) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else { throw Failure.noDisplay }
        let pid = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == pid }
        let filter: SCContentFilter
        if ownApps.isEmpty {
            let own = content.windows.filter { $0.owningApplication?.processID == pid }
            filter = SCContentFilter(display: display, excludingWindows: own)
        } else {
            filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        }
        let config = SCStreamConfiguration()
        let size = SelectionGeometry.pixelSize(for: displayRect, scale: scale)
        config.sourceRect = displayRect
        config.width = size.width
        config.height = size.height
        config.showsCursor = false
        config.captureResolution = .best
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}

extension NSScreen {
    var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
