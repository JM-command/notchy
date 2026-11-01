import AppKit
import ScreenToolsCore

/// Contenu d'un overlay pour un écran. Les coordonnées sont locales à l'écran (origine en bas à gauche).
@MainActor
protocol OverlayContent: NSView {
    func begin()
    func end()
    /// Position du curseur dans l'écran, ou nil s'il est sur un autre écran.
    func cursorMoved(_ local: CGPoint?)
    func settingsChanged()
    /// Bouton principal enfoncé ou relâché (n'importe où sur l'écran).
    func pointerPressed(_ down: Bool)
}

extension OverlayContent {
    func pointerPressed(_ down: Bool) {}
}

final class OverlayPanel: NSPanel {
    var interactive = false
    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }
}

extension NSScreen {
    var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Une fenêtre overlay par écran. Recréée au changement d'écrans, réaffichée au changement de Space.
/// Changer d'outil réutilise les fenêtres : seul le contenu est remplacé.
@MainActor
final class OverlayManager {
    final class Surface {
        let screen: NSScreen
        let panel: OverlayPanel
        var content: OverlayContent?
        init(screen: NSScreen, panel: OverlayPanel) { self.screen = screen; self.panel = panel }
    }

    private(set) var surfaces: [Surface] = []
    private var factory: ((NSScreen) -> OverlayContent)?
    private var interactive = false
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var observers: [NSObjectProtocol] = []

    var isShown: Bool { factory != nil }
    /// Option + molette : nombre de crans (positif = vers le haut).
    var onOptionScroll: ((Int) -> Void)?
    var onTab: (() -> Void)?
    private var keyGlobalMonitor: Any?
    private var keyLocalMonitor: Any?

    init() {
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.screensChanged() } })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.reassert() } })
    }

    func show(interactive: Bool, factory: @escaping (NSScreen) -> OverlayContent) {
        self.factory = factory
        self.interactive = interactive
        if surfaces.map({ $0.screen.displayID }) == NSScreen.screens.map({ $0.displayID })
            && zip(surfaces, NSScreen.screens).allSatisfy({ $0.screen.frame == $1.frame }) {
            surfaces.forEach(install)
        } else {
            rebuild()
        }
        startMonitors()
        pointerMoved()
    }

    func hide() {
        factory = nil
        stopMonitors()
        teardown()
    }

    func settingsChanged() { surfaces.forEach { $0.content?.settingsChanged() } }

    func describe() -> String {
        surfaces.map { s in
            let p = s.panel
            return "écran \(s.screen.localizedName) id=\(s.screen.displayID) frame=\(NSStringFromRect(s.screen.frame)) panel=\(NSStringFromRect(p.frame)) level=\(p.level.rawValue) sharingType=\(p.sharingType.rawValue) visible=\(p.isVisible) key=\(p.isKeyWindow) windowNumber=\(p.windowNumber)"
        }.joined(separator: "\n")
    }

    // MARK: - Fenêtres

    private func makePanel(for screen: NSScreen) -> OverlayPanel {
        let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.setFrame(screen.frame, display: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.sharingType = .readOnly   // les overlays doivent apparaître dans les captures
        return panel
    }

    private func install(_ s: Surface) {
        guard let factory else { return }
        s.content?.end()
        let content = factory(s.screen)
        content.frame = NSRect(origin: .zero, size: s.screen.frame.size)
        content.autoresizingMask = [.width, .height]
        s.panel.interactive = interactive
        s.panel.ignoresMouseEvents = !interactive
        s.panel.contentView = content
        s.content = content
        content.begin()
        s.panel.orderFrontRegardless()
        if interactive {
            s.panel.makeKey()
            s.panel.makeFirstResponder(content)
        }
    }

    private func teardown() {
        for s in surfaces {
            s.content?.end()
            s.panel.orderOut(nil)
            s.panel.contentView = nil
        }
        surfaces = []
    }

    private func rebuild() {
        teardown()
        surfaces = NSScreen.screens.map { Surface(screen: $0, panel: makePanel(for: $0)) }
        surfaces.forEach(install)
    }

    private func screensChanged() {
        guard isShown else { return }
        rebuild()
        pointerMoved()
    }

    private func reassert() {
        guard isShown else { return }
        for s in surfaces {
            s.panel.orderFrontRegardless()
        }
        if interactive, let s = surfaces.first(where: { $0.screen.frame.contains(NSEvent.mouseLocation) }) ?? surfaces.first {
            s.panel.makeKey()
        }
        pointerMoved()
    }

    // MARK: - Curseur

    private func startMonitors() {
        guard globalMonitor == nil else { return }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        let buttons: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp]
        let all = moves.union(buttons).union(.scrollWheel)
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: all) { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: all) { [weak self] e in
            MainActor.assumeIsolated { self?.handle(e) }
            return e
        }
        // Tab : le monitor global ne reçoit rien sans Accessibilité, le local couvre la fenêtre clé (dessin).
        keyGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated { if self?.tabShouldToggle(e) == true { self?.onTab?() } }
        }
        keyLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated {
                if self?.tabShouldToggle(e) == true { self?.onTab?(); return nil }
                return e
            }
        }
    }

    private func tabShouldToggle(_ e: NSEvent) -> Bool {
        let editing = NSApp.keyWindow?.firstResponder is NSText
        let mods = !e.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty
        return TabKeyPolicy.shouldToggleToolbar(keyCode: e.keyCode, hasModifiers: mods, isEditingText: editing)
    }

    private func handle(_ e: NSEvent) {
        switch e.type {
        case .leftMouseDown, .leftMouseUp:
            let down = e.type == .leftMouseDown
            surfaces.forEach { $0.content?.pointerPressed(down) }
        case .scrollWheel:
            guard e.modifierFlags.contains(.option) else { return }
            let d = e.scrollingDeltaY
            let clicks = e.hasPreciseScrollingDeltas ? Int((d / 10).rounded()) : Int(d.rounded())
            if clicks != 0 { onOptionScroll?(clicks) }
        default:
            pointerMoved()
        }
    }

    private func stopMonitors() {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
        if let m = keyGlobalMonitor { NSEvent.removeMonitor(m) }
        if let m = keyLocalMonitor { NSEvent.removeMonitor(m) }
        globalMonitor = nil; localMonitor = nil; keyGlobalMonitor = nil; keyLocalMonitor = nil
    }

    private func pointerMoved() {
        let p = NSEvent.mouseLocation
        for s in surfaces {
            let f = s.screen.frame
            s.content?.cursorMoved(f.contains(p) ? CGPoint(x: p.x - f.minX, y: p.y - f.minY) : nil)
        }
    }
}
