//
//  DepotItemDragSource.swift
//  Notchy
//
//  Vue AppKit posée sur chaque carte : sélection au clic, glisser sortant de toute la sélection
//  vers Finder, un navigateur ou un mail, et menu contextuel. Inspiré de DraggableClickView
//  du Shelf de Boring Notch (GPL-3.0).
//

import AppKit
import DepotCore
import SwiftUI

struct DepotItemDragSource: NSViewRepresentable {
    let item: DepotItem
    let controller: DepotController

    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.item = item
        view.controller = controller
        return view
    }

    func updateNSView(_ view: DragView, context: Context) {
        view.item = item
        view.controller = controller
    }

    @MainActor
    final class DragView: NSView, NSDraggingSource {
        var item: DepotItem!
        var controller: DepotController!
        private var mouseDownPoint: NSPoint?
        private var dragged = false

        /// Le coin haut droit reste au bouton croix de SwiftUI.
        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = convert(point, from: superview)
            let corner = NSRect(x: bounds.maxX - 26, y: isFlipped ? 0 : bounds.maxY - 26, width: 26, height: 26)
            return corner.contains(local) ? nil : super.hitTest(point)
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            let extend = event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift)
            mouseDownPoint = event.locationInWindow
            dragged = false
            if event.clickCount == 2 {
                controller.open(item)
                return
            }
            controller.mouseDown(on: item, extend: extend)
        }

        override func mouseUp(with event: NSEvent) {
            let extend = event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift)
            if !dragged, event.clickCount < 2 { controller.mouseUpWithoutDrag(on: item, extend: extend) }
            mouseDownPoint = nil
        }

        override func mouseDragged(with event: NSEvent) {
            guard !dragged, let start = mouseDownPoint else { return }
            guard hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4 else { return }
            dragged = true
            let point = convert(event.locationInWindow, from: nil)
            let draggingItems = controller.targets(for: item).enumerated().map { index, target -> NSDraggingItem in
                let url = controller.url(for: target) as NSURL
                let dragItem = NSDraggingItem(pasteboardWriter: url)
                let size: CGFloat = 56
                let offset = CGFloat(index) * 6
                dragItem.setDraggingFrame(
                    NSRect(x: point.x - size / 2 + offset, y: point.y - size / 2 - offset, width: size, height: size),
                    contents: controller.thumbnail(for: target))
                return dragItem
            }
            controller.isDraggingOut = true
            beginDraggingSession(with: draggingItems, event: event, source: self)
        }

        nonisolated func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            .copy
        }

        nonisolated func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            Task { @MainActor in
                // Laisse passer le lâcher éventuel sur la notch avant de ré-autoriser les dépôts.
                try? await Task.sleep(for: .milliseconds(300))
                self.controller.isDraggingOut = false
            }
        }

        // MARK: Menu contextuel

        override func menu(for event: NSEvent) -> NSMenu? {
            controller.mouseDown(on: item, extend: false)
            let targets = controller.targets(for: item)
            let menu = NSMenu()
            menu.addItem(Self.entry("Ouvrir") { [controller, item] in controller?.open(item!) })
            menu.addItem(Self.entry("Révéler dans le Finder") { [controller, item] in controller?.reveal(item!) })
            menu.addItem(Self.entry("Copier le chemin") { [controller] in controller?.copyPaths(targets) })
            menu.addItem(.separator())
            menu.addItem(Self.entry(targets.count > 1 ? "Retirer \(targets.count) éléments" : "Retirer") { [controller] in
                targets.count == 1 ? controller?.removeWithUndo(targets[0]) : controller?.remove(targets)
            })
            return menu
        }

        private static func entry(_ title: String, _ action: @escaping () -> Void) -> NSMenuItem {
            let entry = ClosureMenuItem(title: title, action: action)
            return entry
        }
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, action: @escaping () -> Void) {
        handler = action
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) non utilisé") }

    @objc private func fire() { handler() }
}
