import AppKit
import QuartzCore
import ScreenToolsCore

/// Halo qui suit le curseur, avec anneau animé au clic. Calques Core Animation : aucun redessin par mouvement.
@MainActor
final class HighlightContent: NSView, OverlayContent {
    private let settings: () -> HighlightSettings
    private let halo = CAShapeLayer()
    private var cursor: CGPoint?
    private var pressed = false

    init(settings: @escaping () -> HighlightSettings) {
        self.settings = settings
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(halo)
        halo.isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isOpaque: Bool { false }

    func begin() {}
    func end() { cursor = nil; halo.isHidden = true }
    func settingsChanged() { update() }

    func cursorMoved(_ local: CGPoint?) { cursor = local; update() }

    func pointerPressed(_ down: Bool) {
        pressed = down
        update()
        if down, let c = cursor, settings().clickAnimation { ring(at: c) }
    }

    private func update() {
        let s = settings()
        guard let c = cursor, !s.showOnlyOnClick || pressed else { halo.isHidden = true; return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let r = s.size / 2
        halo.path = ShapePath.path(s.shape, in: ShapePath.frame(s.shape, center: .zero, radius: r))
        halo.position = c
        halo.fillColor = s.color.nsColor.withAlphaComponent(s.opacity).cgColor
        halo.strokeColor = s.color.nsColor.withAlphaComponent(min(1, s.opacity + 0.4)).cgColor
        halo.lineWidth = 2
        halo.isHidden = false
        CATransaction.commit()
    }

    private func ring(at c: CGPoint) {
        let s = settings()
        let r = s.size / 2
        let ring = CAShapeLayer()
        ring.path = ShapePath.path(s.shape, in: ShapePath.frame(s.shape, center: .zero, radius: r))
        ring.position = c
        ring.fillColor = nil
        ring.strokeColor = s.color.nsColor.cgColor
        ring.lineWidth = 3
        layer?.addSublayer(ring)
        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        let scale = CABasicAnimation(keyPath: "transform.scale"); scale.fromValue = 0.6; scale.toValue = 1.8
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 1; fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]; group.duration = 0.45
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.fillMode = .forwards; group.isRemovedOnCompletion = false
        ring.add(group, forKey: "ring")
        CATransaction.commit()
    }
}
