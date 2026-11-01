//
//  SelectionOverlay.swift
//  Notchy
//
//  Overlay de sélection de zone, une fenêtre par écran. Réécrit pour Notchy en s'inspirant du parcours
//  de macshot (GPL-3.0, sw33tLie) : voile sombre, cadre clair, taille en pixels, Échap pour annuler.
//

import AppKit
import CaptureCore

public struct AreaSelection {
    public let screen: NSScreen
    /// Coordonnées de l'écran, origine en bas à gauche.
    public let rect: CGRect
}

private final class SelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class SelectionView: NSView {
    var onFinish: ((CGRect?) -> Void)?
    private var anchor: CGPoint?
    private var current: CGPoint?
    private var cursor: CGPoint?
    var scale: CGFloat = 2

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate],
                                       owner: self, userInfo: nil))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    private var selection: CGRect? {
        guard let a = anchor, let c = current else { return nil }
        return SelectionGeometry.rect(from: a, to: c, within: bounds.size)
    }

    override func mouseMoved(with event: NSEvent) {
        cursor = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        anchor = convert(event.locationInWindow, from: nil)
        current = anchor
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        cursor = current
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        let rect = selection
        anchor = nil; current = nil
        if let rect, SelectionGeometry.isUsable(rect) { onFinish?(rect) } else { needsDisplay = true }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onFinish?(nil) } else { super.keyDown(with: event) }
    }

    override func rightMouseDown(with event: NSEvent) { onFinish?(nil) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.32).setFill()
        bounds.fill()
        if let rect = selection {
            NSColor.clear.setFill()
            rect.fill(using: .copy)
            NSColor.white.withAlphaComponent(0.95).setStroke()
            let border = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
            border.lineWidth = 1
            border.stroke()
            drawLabel("\(Int(rect.width * scale)) × \(Int(rect.height * scale))", near: rect)
        } else if let cursor {
            NSColor.white.withAlphaComponent(0.6).setStroke()
            let h = NSBezierPath(); h.move(to: CGPoint(x: 0, y: cursor.y)); h.line(to: CGPoint(x: bounds.maxX, y: cursor.y))
            let v = NSBezierPath(); v.move(to: CGPoint(x: cursor.x, y: 0)); v.line(to: CGPoint(x: cursor.x, y: bounds.maxY))
            [h, v].forEach { $0.lineWidth = 0.5; $0.stroke() }
        }
    }

    private func drawLabel(_ text: String, near rect: CGRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let pill = NSRect(x: rect.minX, y: max(2, rect.minY - size.height - 10), width: size.width + 12, height: size.height + 4)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 6, yRadius: 6).fill()
        (text as NSString).draw(at: NSPoint(x: pill.minX + 6, y: pill.minY + 2), withAttributes: attrs)
    }
}

/// Affiche l'overlay sur tous les écrans et rend la sélection, ou nil si l'utilisateur annule.
@MainActor
public final class SelectionOverlay {
    private var panels: [SelectionPanel] = []
    private var continuation: CheckedContinuation<AreaSelection?, Never>?

    public init() {}

    public var isActive: Bool { continuation != nil }

    public func select() async -> AreaSelection? {
        guard continuation == nil else { return nil }
        return await withCheckedContinuation { (c: CheckedContinuation<AreaSelection?, Never>) in
            continuation = c
            for screen in NSScreen.screens {
                let panel = SelectionPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                           backing: .buffered, defer: false)
                panel.setFrame(screen.frame, display: false)
                panel.level = .screenSaver
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
                panel.backgroundColor = .clear
                panel.isOpaque = false
                panel.hasShadow = false
                panel.hidesOnDeactivate = false
                panel.isReleasedWhenClosed = false
                panel.sharingType = .none
                let view = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
                view.scale = screen.backingScaleFactor
                view.autoresizingMask = [.width, .height]
                view.onFinish = { [weak self] rect in
                    self?.finish(rect.map { AreaSelection(screen: screen, rect: $0) })
                }
                panel.contentView = view
                panel.orderFrontRegardless()
                panels.append(panel)
            }
            NSApp.activate(ignoringOtherApps: true)
            let target = panels.first { $0.frame.contains(NSEvent.mouseLocation) } ?? panels.first
            target?.makeKey()
            target?.makeFirstResponder(target?.contentView)
        }
    }

    public func cancel() { finish(nil) }

    private func finish(_ selection: AreaSelection?) {
        guard let c = continuation else { return }
        continuation = nil
        panels.forEach { $0.orderOut(nil); $0.contentView = nil }
        panels = []
        NSCursor.arrow.set()
        c.resume(returning: selection)
    }
}
