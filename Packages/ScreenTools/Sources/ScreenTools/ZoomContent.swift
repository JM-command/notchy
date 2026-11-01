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
    private let borderLayer = CAShapeLayer()
    private var capture: ZoomCapture?
    private var cursor: CGPoint?

    init(screen: NSScreen, settings: @escaping () -> ZoomSettings, onError: @escaping (String) -> Void) {
        self.screen = screen; self.settings = settings; self.onError = onError
        super.init(frame: .zero)
        wantsLayer = true
        lens.wantsLayer = true
        lens.isHidden = true
        lens.layer?.masksToBounds = true
        lens.layer?.backgroundColor = NSColor(white: 0, alpha: 0.25).cgColor
        imageLayer.magnificationFilter = .linear
        imageLayer.contentsGravity = .resize
        lens.layer?.addSublayer(imageLayer)
        borderLayer.fillColor = nil
        borderLayer.isHidden = true
        lens.layer?.addSublayer(borderLayer)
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
        applyShape(s, size: layout.lensFrame.size)
        imageLayer.frame = layout.contentFrame
        CATransaction.commit()
    }

    /// Forme, bordure et masque de la loupe (le losange passe par un masque, les autres par le rayon des coins).
    private func applyShape(_ s: ZoomSettings, size: CGSize) {
        guard let layer = lens.layer else { return }
        let w = size.width
        let radius: CGFloat
        switch s.shape {
        case .circle: radius = w / 2
        case .squircle: radius = w * 0.3
        case .rectangle: radius = 6
        case .rhombus: radius = 0
        }
        if s.shape == .rhombus {
            let m = CAShapeLayer()
            m.path = ShapePath.path(.rhombus, in: CGRect(origin: .zero, size: size))
            layer.mask = m
            layer.borderWidth = 0
        } else {
            layer.mask = nil
            layer.borderWidth = s.borderWidth
            layer.borderColor = s.borderColor.nsColor.cgColor
        }
        layer.cornerRadius = radius
        borderLayer.isHidden = s.shape != .rhombus || s.borderWidth == 0
        if s.shape == .rhombus {
            borderLayer.frame = CGRect(origin: .zero, size: size)
            borderLayer.path = ShapePath.path(.rhombus, in: CGRect(origin: .zero, size: size))
            borderLayer.strokeColor = s.borderColor.nsColor.cgColor
            borderLayer.lineWidth = s.borderWidth * 2   // moitié extérieure coupée par le masque du parent
        }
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
