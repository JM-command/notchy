import AppKit
import QuartzCore
import ScreenToolsCore

/// Loupe en direct qui suit le curseur. L'image de l'écran entier est agrandie dans un calque
/// décalé, masqué par la loupe ; la géométrie vient de `ZoomGeometry`.
@MainActor
final class ZoomContent: NSView, OverlayContent {
    private let settings: () -> ZoomSettings
    private let screen: NSScreen
    private let onError: (String) -> Void
    private let lens = NSView()
    private let imageLayer = CALayer()
    private var capture: ZoomCapture?
    private var cursor: CGPoint?

    init(screen: NSScreen, settings: @escaping () -> ZoomSettings, onError: @escaping (String) -> Void) {
        self.screen = screen; self.settings = settings; self.onError = onError
        super.init(frame: .zero)
        wantsLayer = true
        lens.wantsLayer = true
        lens.isHidden = true
        lens.layer?.masksToBounds = true
        lens.layer?.borderWidth = 3
        lens.layer?.borderColor = NSColor(white: 1, alpha: 0.9).cgColor
        lens.layer?.backgroundColor = NSColor(white: 0, alpha: 0.25).cgColor
        imageLayer.magnificationFilter = .linear
        imageLayer.contentsGravity = .resize
        lens.layer?.addSublayer(imageLayer)
        addSubview(lens)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isOpaque: Bool { false }

    func begin() {}

    func end() {
        cursor = nil
        lens.isHidden = true
        stopCapture()
    }

    func settingsChanged() {
        stopCapture()          // la cadence peut avoir changé : le flux repart au prochain mouvement
        relayout()
        if cursor != nil { startCaptureIfNeeded() }
    }

    func cursorMoved(_ local: CGPoint?) {
        cursor = local
        guard local != nil else {
            lens.isHidden = true
            stopCapture()
            return
        }
        relayout()
        lens.isHidden = false
        startCaptureIfNeeded()
    }

    private func relayout() {
        guard let c = cursor else { return }
        let s = settings()
        let layout = ZoomGeometry.layout(cursor: c, screenSize: screen.frame.size, lensSize: s.lensSize, factor: s.factor)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lens.frame = layout.lensFrame
        lens.layer?.cornerRadius = s.circular ? layout.lensFrame.width / 2 : 18
        imageLayer.frame = layout.contentFrame
        CATransaction.commit()
    }

    private func startCaptureIfNeeded() {
        if capture?.isRunning == true { return }
        let scale = screen.backingScaleFactor
        let layer = LayerBox(imageLayer)
        let cap = ZoomCapture(
            displayID: screen.displayID,
            pixelSize: CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale),
            fps: settings().framesPerSecond
        ) { surface in
            DispatchQueue.main.async {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.layer.contents = surface
                CATransaction.commit()
            }
        }
        capture = cap
        Task { @MainActor [weak self] in
            do { try await cap.start() } catch {
                self?.onError("Zoom: capture impossible (\(error.localizedDescription)). Vérifier Enregistrement d'écran dans Réglages Système.")
                self?.capture = nil
            }
        }
    }

    private func stopCapture() {
        guard let cap = capture else { return }
        capture = nil
        Task { @MainActor in await cap.stop() }
    }
}


/// Le calque n'est touché que sur le thread principal ; la boîte évite l'avertissement de Sendable.
private final class LayerBox: @unchecked Sendable {
    let layer: CALayer
    init(_ layer: CALayer) { self.layer = layer }
}
