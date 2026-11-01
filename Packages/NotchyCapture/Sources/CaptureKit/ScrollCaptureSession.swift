//
//  ScrollCaptureSession.swift
//  Notchy
//
//  Capture défilante : une zone est choisie, puis l'utilisateur fait défiler le contenu pendant que la session
//  capture la zone en boucle et assemble les bandes (`ScrollStitcher`). Les fenêtres de la session laissent passer
//  la souris et le défilement (cadre) ; seule la petite pastille de contrôle est cliquable.
//  Algorithme d'assemblage adapté de macshot (GPL-3.0, sw33tLie).
//

import AppKit
import CaptureCore

/// Le stitcher n'est pas thread-safe : tout passe par cette file série.
private final class StitchWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "ch.irixia.notchy.scrollstitch", qos: .userInitiated)
    private var stitcher: ScrollStitcher?
    private(set) var busy = false
    private(set) var height = 0
    private(set) var strips = 0

    func add(_ frame: CGImage, onMain: @escaping @Sendable () -> Void) {
        busy = true
        queue.async { [self] in
            if let stitcher {
                stitcher.add(frame)
            } else {
                stitcher = ScrollStitcher(firstFrame: frame)
            }
            let h = stitcher?.image.height ?? 0, s = stitcher?.appendedStrips ?? 0
            DispatchQueue.main.async { [self] in
                height = h; strips = s; busy = false
                onMain()
            }
        }
    }

    func finish(_ completion: @escaping @Sendable (CGImage?) -> Void) {
        queue.async { [self] in
            let image = stitcher?.finish()
            DispatchQueue.main.async { completion(image) }
        }
    }
}

private final class PassThroughPanel: NSPanel {
    override var canBecomeKey: Bool { false }
}

@MainActor
public final class ScrollCaptureSession {
    /// Image assemblée, ou nil si la session est annulée.
    public var onFinish: ((CGImage?) -> Void)?
    public var onStatus: ((String) -> Void)?

    /// Au-delà, on termine tout seul : une image de cette taille pèse plusieurs centaines de Mo.
    public static let maximumHeightPixels = 30_000
    public static let frameInterval: Duration = .milliseconds(250)

    private let selection: AreaSelection
    private let worker = StitchWorker()
    private var framePanel: PassThroughPanel?
    private var controlPanel: PassThroughPanel?
    private let label = NSTextField(labelWithString: "")
    private var loop: Task<Void, Never>?
    private var ended = false

    public init(selection: AreaSelection) { self.selection = selection }

    public var isRunning: Bool { loop != nil && !ended }

    public func start() {
        guard loop == nil else { return }
        updateLabel()
        showPanels()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, !self.ended else { return }
                await self.tick()
                try? await Task.sleep(for: Self.frameInterval)
            }
        }
    }

    public func finish() { end(cancelled: false) }
    public func cancel() { end(cancelled: true) }

    // MARK: Boucle

    private func tick() async {
        guard !worker.busy else { return }
        guard let frame = try? await ScreenGrabber.grab(viewRect: selection.rect, on: selection.screen), !ended else { return }
        worker.add(frame) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.updateLabel()
                if self.worker.height >= Self.maximumHeightPixels { self.finish() }
            }
        }
    }

    private func end(cancelled: Bool) {
        guard !ended else { return }
        ended = true
        loop?.cancel()
        closePanels()
        if cancelled {
            onFinish?(nil)
        } else {
            worker.finish { [weak self] image in
                Task { @MainActor in self?.onFinish?(image) }
            }
        }
    }

    private func updateLabel() {
        let scale = selection.screen.backingScaleFactor
        let text = worker.strips == 0
            ? "Fais défiler. Entrée pour finir, Échap pour annuler"
            : "\(worker.strips + 1) bandes, \(Int(CGFloat(worker.height) / scale)) pt. Entrée pour finir"
        label.stringValue = text
        onStatus?(text)
    }

    // MARK: Fenêtres

    private func makePanel(frame: NSRect, passThrough: Bool) -> PassThroughPanel {
        let panel = PassThroughPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.sharingType = .none
        panel.ignoresMouseEvents = passThrough
        return panel
    }

    private func showPanels() {
        let origin = selection.screen.frame.origin
        let region = selection.rect.offsetBy(dx: origin.x, dy: origin.y)

        // Cadre dessiné autour de la zone, jamais dedans : il ne doit pas entrer dans les captures.
        let frameRect = region.insetBy(dx: -3, dy: -3)
        let border = makePanel(frame: frameRect, passThrough: true)
        border.contentView = BorderView(frame: NSRect(origin: .zero, size: frameRect.size))
        border.orderFrontRegardless()
        framePanel = border

        // Pastille de contrôle, au-dessus ou en dessous de la zone selon la place.
        let controls = ControlView(label: label, onFinish: { [weak self] in self?.finish() }, onCancel: { [weak self] in self?.cancel() })
        let size = controls.fittingSize
        let screenFrame = selection.screen.frame
        var y = region.maxY + 10
        if y + size.height > screenFrame.maxY - 4 { y = max(screenFrame.minY + 4, region.minY - size.height - 10) }
        let x = min(max(screenFrame.minX + 4, region.midX - size.width / 2), screenFrame.maxX - size.width - 4)
        let panel = makePanel(frame: NSRect(x: x, y: y, width: size.width, height: size.height), passThrough: false)
        panel.contentView = controls
        panel.orderFrontRegardless()
        controlPanel = panel
    }

    private func closePanels() {
        [framePanel, controlPanel].forEach { $0?.orderOut(nil); $0?.contentView = nil }
        framePanel = nil
        controlPanel = nil
    }
}

private final class BorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemPink.withAlphaComponent(0.95).setStroke()
        let path = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        path.setLineDash([6, 4], count: 2, phase: 0)
        path.stroke()
    }
}

private final class ControlView: NSView {
    private let onFinish: () -> Void
    private let onCancel: () -> Void

    init(label: NSTextField, onFinish: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.onFinish = onFinish
        self.onCancel = onCancel
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.85).cgColor
        layer?.cornerRadius = 10
        label.textColor = .white
        label.font = .systemFont(ofSize: 11, weight: .medium)
        let done = NSButton(title: "Terminer", target: self, action: #selector(finishTapped))
        let cancel = NSButton(title: "Annuler", target: self, action: #selector(cancelTapped))
        [done, cancel].forEach { $0.bezelStyle = .rounded; $0.controlSize = .small }
        let stack = NSStackView(views: [label, done, cancel])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 12, bottom: 6, right: 8)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func finishTapped() { onFinish() }
    @objc private func cancelTapped() { onCancel() }
}
