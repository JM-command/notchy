//
//  DepotDragWatcher.swift
//  Notchy
//
//  Détecte un glisser de contenu (fichier, lien, texte, image) qui entre dans la zone de la notch,
//  pour l'ouvrir sur l'onglet Dépôt. Adapté du DragDetector de Boring Notch (GPL-3.0).
//

import AppKit
import UniformTypeIdentifiers

@MainActor
final class DepotDragWatcher {
    var onEnter: ((NSScreen) -> Void)?
    var onEnd: (() -> Void)?

    private var monitors: [Any] = []
    private var changeCount = -1
    private var isDragging = false
    private var isContentDragging = false
    private var insideScreen: NSScreen?
    private let dragPasteboard = NSPasteboard(name: .drag)

    func start() {
        stop()
        let down = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            Task { @MainActor in self?.begin() }
        }
        let dragged = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            Task { @MainActor in self?.move() }
        }
        let up = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            Task { @MainActor in self?.end() }
        }
        monitors = [down, dragged, up].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        isDragging = false
        isContentDragging = false
        insideScreen = nil
    }

    private func begin() {
        changeCount = dragPasteboard.changeCount
        isDragging = true
        isContentDragging = false
        insideScreen = nil
    }

    private func move() {
        guard isDragging else { return }
        if !isContentDragging, dragPasteboard.changeCount != changeCount, hasDroppableContent() {
            isContentDragging = true
        }
        guard isContentDragging else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { Self.region(on: $0).contains(mouse) }
        if let screen, screen != insideScreen { onEnter?(screen) }
        insideScreen = screen
    }

    private func end() {
        let wasContent = isContentDragging
        isDragging = false
        isContentDragging = false
        insideScreen = nil
        if wasContent { onEnd?() }
    }

    private func hasDroppableContent() -> Bool {
        let accepted: [NSPasteboard.PasteboardType] = [
            .fileURL, .URL, .string, .tiff, .png,
            NSPasteboard.PasteboardType(UTType.url.identifier),
        ]
        return dragPasteboard.types?.contains(where: accepted.contains) ?? false
    }

    /// Zone sensible : le dessus de la notch fermée, un peu élargi.
    private static func region(on screen: NSScreen) -> CGRect {
        let closed = getClosedNotchSize(screenUUID: screen.displayUUID)
        let width = closed.width + 120
        let height = max(closed.height, 24) + 24
        return CGRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - height, width: width, height: height)
    }
}
