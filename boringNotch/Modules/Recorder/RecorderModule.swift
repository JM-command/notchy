//
//  RecorderModule.swift
//  Notchy
//
//  Module Enregistreur (phase 1) : écran en MP4 avec bulle caméra flottante, piloté depuis la notch
//  ou par raccourci. Distinct du « Mode enregistrement » (RecordingMode) qui masque la notch.
//  Observation de comportement d'outils du même genre seulement, aucun code repris.
//  Rien ne quitte la machine : pas d'envoi réseau.
//

import AppKit
import AVFoundation
import Defaults
import DepotCore
import KeyboardShortcuts
import RecorderCore
import RecorderKit
import SwiftUI

@MainActor
final class RecorderTimerModel: ObservableObject {
    @Published var elapsed: TimeInterval = 0
    var text: String { RecordingClock.format(elapsed) }
}

@MainActor
final class RecorderModule: ObservableObject {
    static let shared = RecorderModule()

    @Published private(set) var state: RecorderState = .idle
    /// Durée enregistrée, séparée de l'état pour que seules les vues du minuteur se rafraîchissent.
    let timer = RecorderTimerModel()
    @Published private(set) var notice: String?
    @Published private(set) var thumbnail: NSImage?
    @Published private(set) var lastDuration: TimeInterval = 0
    @Published var settings: RecorderSettings {
        didSet {
            Defaults[.recorderSettingsData] = try? JSONEncoder().encode(settings)
            bubble.apply(size: settings.bubbleSize, mirror: settings.mirror)
        }
    }
    /// Appelé quand un enregistrement se termine : ouvre la notch sur l'onglet Enregistreur.
    var onResult: (() -> Void)?

    private let engine = ScreenRecorder()
    private let bubble = CameraBubble()
    private var clock = RecordingClock()
    private var ticker: Timer?
    private var started = false

    private init() {
        var loaded = RecorderSettings()
        if let data = Defaults[.recorderSettingsData], let decoded = try? JSONDecoder().decode(RecorderSettings.self, from: data) {
            loaded = decoded
        }
        settings = loaded
        engine.onFailure = { [weak self] message in
            Task { @MainActor in self?.handleFailure(message) }
        }
    }

    var isActive: Bool { state.isActive }
    var finishedURL: URL? {
        if case .finished(let url) = state { return url }
        return nil
    }

    // MARK: Cycle de vie

    func start() {
        guard !started else { return }
        started = true
        KeyboardShortcuts.onKeyDown(for: .recorderToggle) { [weak self] in
            Task { @MainActor in self?.toggle() }
        }
    }

    func stop() {
        guard started else { return }
        started = false
        KeyboardShortcuts.disable(.recorderToggle)
        if state.isActive { Task { await abort() } }
    }

    // MARK: Actions

    /// Raccourci global : démarre, ou arrête si ça tourne.
    func toggle() {
        switch state {
        case .recording, .paused: Task { await finish() }
        case .idle, .finished, .failed: Task { await begin() }
        case .preparing, .finishing: break
        }
    }

    func pause() {
        guard apply(.pause) else { return }
        engine.pause()
        clock.pause(at: Date())
        tick()
    }

    func resume() {
        guard apply(.resume) else { return }
        engine.resume()
        clock.resume(at: Date())
    }

    func dismissResult() {
        guard apply(.dismiss) else { return }
        thumbnail = nil
        notice = nil
    }

    func begin() async {
        guard apply(.start) else { return }
        notice = nil
        thumbnail = nil
        timer.elapsed = 0

        guard RecorderPermissions.screenGranted else {
            RecorderPermissions.requestScreen()
            fail("Autorise Notchy dans Réglages Système > Confidentialité > Enregistrement de l'écran, puis relance l'app.")
            return
        }
        var useCamera = settings.cameraEnabled
        if useCamera, !(await RecorderPermissions.requestCamera()) {
            useCamera = false
            notice = "Caméra refusée : enregistrement sans bulle. Autorise-la dans Réglages Système."
        }
        var useMic = settings.microphoneEnabled
        if useMic, !(await RecorderPermissions.requestMicrophone()) {
            useMic = false
            notice = "Micro refusé : enregistrement sans son. Autorise-le dans Réglages Système."
        }
        guard state == .preparing else { return }

        let screen = Self.targetScreen()
        var keep: [Int] = []
        if useCamera {
            do {
                try bubble.show(size: settings.bubbleSize, mirror: settings.mirror, on: screen)
                try? await Task.sleep(for: .milliseconds(450))
                if settings.bubbleInVideo, let number = bubble.windowNumber { keep = [number] }
            } catch {
                notice = error.localizedDescription
            }
        }
        guard state == .preparing else { bubble.hide(); return }

        let url = RecorderOutput.nextURL(settings: settings)
        let displayID = (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
        do {
            try await engine.start(.init(displayID: displayID, outputURL: url, microphone: useMic, keepWindowNumbers: keep))
        } catch {
            bubble.hide()
            fail(error.localizedDescription)
            return
        }
        guard apply(.started) else { return }
        clock.start(at: Date())
        startTicker()
    }

    func finish() async {
        guard apply(.stop) else { return }
        stopTicker()
        tick()
        let duration = timer.elapsed
        clock.reset()
        do {
            let url = try await engine.stop()
            bubble.hide()
            lastDuration = duration
            _ = apply(.finished(url))
            loadThumbnail(for: url)
            onResult?()
        } catch {
            bubble.hide()
            fail(error.localizedDescription)
            onResult?()
        }
    }

    private func abort() async {
        stopTicker()
        clock.reset()
        await engine.cancel()
        bubble.hide()
        state = .idle
        timer.elapsed = 0
    }

    private func handleFailure(_ message: String) {
        guard state.isActive else { return }
        stopTicker()
        clock.reset()
        Task {
            await engine.cancel()
            bubble.hide()
            fail(message)
            onResult?()
        }
    }

    // MARK: Fichier terminé

    func open(_ url: URL) { NSWorkspace.shared.open(url) }

    func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    func sendToDepot(_ url: URL) {
        guard let provider = NSItemProvider(contentsOf: url) else { return }
        DepotController.shared.ingest([provider])
    }

    func openOutputFolder() {
        let folder = settings.outputFolder()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    private func loadThumbnail(for url: URL) {
        Task.detached {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 480, height: 300)
            let image = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image
            await MainActor.run {
                guard let image, self.finishedURL == url else { return }
                self.thumbnail = NSImage(cgImage: image, size: .zero)
            }
        }
    }

    // MARK: Interne

    @discardableResult
    private func apply(_ event: RecorderEvent) -> Bool {
        guard let next = RecorderTransition.next(from: state, on: event) else { return false }
        state = next
        return true
    }

    private func fail(_ message: String) {
        state = .failed(message)
        notice = nil
        timer.elapsed = 0
    }

    private func startTicker() {
        stopTicker()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() { timer.elapsed = clock.elapsed(at: Date()) }

    /// L'écran de la notch (encoche matérielle) sinon l'écran principal.
    private static func targetScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }
}

extension AppDelegate {
    /// Fin d'enregistrement : la notch s'ouvre sur l'onglet Enregistreur pour montrer le fichier.
    @MainActor
    func openNotchForRecorder() {
        guard !RecordingMode.shared.isOn else { return }
        coordinator.currentView = .recorder
        let targets: [BoringViewModel]
        if Defaults[.showOnAllDisplays] {
            let main = NSScreen.main?.displayUUID.flatMap { viewModels[$0] }
            targets = main.map { [$0] } ?? Array(viewModels.values)
        } else {
            targets = [vm]
        }
        for target in targets where target.notchState == .closed {
            withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { target.open() }
        }
    }
}
