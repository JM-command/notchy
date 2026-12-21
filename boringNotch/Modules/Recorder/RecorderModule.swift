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
    /// Avancement de la conversion GIF (0...1), nil hors conversion.
    @Published private(set) var gifProgress: Double?
    /// GIF issu du dernier MP4 (bouton GIF de l'écran de fin).
    @Published private(set) var gifResult: GifExportResult?
    @Published private(set) var gifError: String?
    /// Problème d'autorisation écran en cours (vue d'échec avec boutons Réglages / Réessayer).
    @Published private(set) var screenIssue: ScreenIssue?
    @Published private(set) var cameras: [DeviceInfo] = []
    @Published private(set) var microphones: [DeviceInfo] = []
    /// Vrai pour un enregistrement lancé en mode GIF : le MP4 n'est qu'un fichier temporaire.
    @Published private(set) var gifOnly = false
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
    private var gifTask: Task<Void, Never>?
    private var pendingGifOnly = false
    private var openedSettings = false
    private var activeObserver: NSObjectProtocol?

    enum ScreenIssue: Equatable {
        case denied
        case granted
        case needsRestart
    }

    private init() {
        var loaded = RecorderSettings()
        if let data = Defaults[.recorderSettingsData], let decoded = try? JSONDecoder().decode(RecorderSettings.self, from: data) {
            loaded = decoded
        }
        settings = loaded
        engine.onFailure = { [weak self] message in
            Task { @MainActor in self?.handleFailure(message) }
        }
        refreshDevices()
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshDevices() }
            }
        }
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.recheckScreenPermission()
                self?.refreshDevices()
            }
        }
    }

    func refreshDevices() {
        cameras = RecorderDevices.cameras()
        microphones = RecorderDevices.microphones()
    }

    /// Valeur du menu caméra : "none", "default" ou l'identifiant du périphérique.
    var cameraTag: String {
        get { DeviceSelection.tag(enabled: settings.cameraEnabled, id: settings.cameraID) }
        set {
            let choice = DeviceSelection.decode(tag: newValue)
            settings.cameraEnabled = choice.enabled
            if choice.enabled { settings.cameraID = choice.id }
        }
    }

    var microphoneTag: String {
        get { settings.microphoneID ?? DeviceSelection.defaultTag }
        set { settings.microphoneID = DeviceSelection.decode(tag: newValue).id }
    }

    var cameraTitle: String {
        DeviceSelection.title(forTag: cameraTag, in: cameras, none: "Aucune caméra", fallback: "Caméra par défaut")
    }

    var microphoneTitle: String {
        DeviceSelection.title(forTag: microphoneTag, in: microphones, none: "Aucun", fallback: "Micro par défaut")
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
        KeyboardShortcuts.onKeyDown(for: .recorderGifToggle) { [weak self] in
            Task { @MainActor in self?.toggle(gif: true) }
        }
    }

    func stop() {
        guard started else { return }
        started = false
        KeyboardShortcuts.disable(.recorderToggle, .recorderGifToggle)
        if state.isActive { Task { await abort() } }
    }

    // MARK: Actions

    /// Raccourci global : démarre, ou arrête si ça tourne.
    func toggle(gif: Bool = false) {
        switch state {
        case .recording, .paused: Task { await finish() }
        case .idle, .finished, .failed: Task { await begin(gifOnly: gif) }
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
        guard gifProgress == nil, apply(.dismiss) else { return }
        thumbnail = nil
        notice = nil
        screenIssue = nil
        gifResult = nil
        gifError = nil
        gifOnly = false
    }

    func begin(gifOnly asGif: Bool = false) async {
        guard apply(.start) else { return }
        notice = nil
        thumbnail = nil
        gifResult = nil
        gifError = nil
        gifProgress = nil
        gifOnly = asGif
        timer.elapsed = 0

        guard RecorderPermissions.screenGranted else {
            RecorderPermissions.requestScreen()
            failScreen(.denied)
            return
        }
        refreshDevices()
        var notices: [String] = []
        var useCamera = settings.cameraEnabled
        var cameraID: String?
        if useCamera {
            let resolved = DeviceSelection.resolve(selectedID: settings.cameraID, available: cameras.map(\.id))
            cameraID = resolved.id
            if resolved.fellBack { notices.append("Caméra choisie introuvable : caméra par défaut utilisée.") }
            if !(await RecorderPermissions.requestCamera()) {
                useCamera = false
                notices.append("Caméra refusée : enregistrement sans bulle. Autorise-la dans Réglages Système.")
            }
        }
        var audioMode = asGif ? AudioSourceMode.none : settings.audioMode
        var micID: String?
        if audioMode.usesMicrophone {
            let resolved = DeviceSelection.resolve(selectedID: settings.microphoneID, available: microphones.map(\.id))
            micID = resolved.id
            if resolved.fellBack { notices.append("Micro choisi introuvable : micro par défaut utilisé.") }
            if !(await RecorderPermissions.requestMicrophone()) {
                audioMode = audioMode.withoutMicrophone
                notices.append("Micro refusé : enregistrement sans micro. Autorise-le dans Réglages Système.")
            }
        }
        notice = notices.isEmpty ? nil : notices.joined(separator: " ")
        guard state == .preparing else { return }

        let screen = Self.targetScreen()
        var keep: [Int] = []
        if useCamera {
            do {
                try bubble.show(size: settings.bubbleSize, mirror: settings.mirror, on: screen, deviceID: cameraID)
                try? await Task.sleep(for: .milliseconds(450))
                if settings.bubbleInVideo, let number = bubble.windowNumber { keep = [number] }
            } catch {
                notice = error.localizedDescription
            }
        }
        guard state == .preparing else { bubble.hide(); return }

        let url = asGif ? Self.temporaryVideoURL() : RecorderOutput.nextURL(settings: settings)
        let displayID = (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
        do {
            try await engine.start(.init(displayID: displayID, outputURL: url, audioMode: audioMode, microphoneID: micID, keepWindowNumbers: keep))
        } catch {
            bubble.hide()
            let ns = error as NSError
            if RecorderErrorText.isScreenPermission(domain: ns.domain, code: ns.code) {
                failScreen(.denied)
            } else {
                fail(RecorderErrorText.message(domain: ns.domain, code: ns.code, fallback: error.localizedDescription))
            }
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
            if gifOnly {
                await finishAsGif(from: url)
                return
            }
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

    // MARK: GIF

    /// Mode GIF : convertit le MP4 temporaire, puis le met à la corbeille.
    private func finishAsGif(from video: URL) async {
        let destination = Self.gifDestination(for: Date(), settings: settings)
        await runGifExport(from: video, to: destination)
        try? FileManager.default.trashItem(at: video, resultingItemURL: nil)
        if let result = gifResult {
            _ = apply(.finished(result.url))
            thumbnail = NSImage(contentsOf: result.url)
        } else {
            fail(gifError ?? "Conversion GIF impossible.")
        }
        onResult?()
    }

    /// Bouton GIF de l'écran de fin : convertit le MP4 enregistré à côté de lui.
    func convertToGif(_ video: URL) {
        guard gifProgress == nil else { return }
        gifTask = Task {
            let name = GifPlan.gifName(forVideoNamed: video.lastPathComponent)
            let destination = RecorderOutput.uniqueURL(in: video.deletingLastPathComponent(), name: name)
            await runGifExport(from: video, to: destination)
        }
    }

    func cancelGif() { gifTask?.cancel() }

    private func runGifExport(from video: URL, to destination: URL) async {
        gifError = nil
        gifResult = nil
        gifProgress = 0
        let fps = settings.gifFPS, width = settings.gifWidth
        let task = Task.detached { () -> Result<GifExportResult, Error> in
            do {
                let r = try await GifExporter.export(source: video, destination: destination, fps: fps, maxWidth: width) { value in
                    Task { @MainActor in
                        if RecorderModule.shared.gifProgress != nil { RecorderModule.shared.gifProgress = value }
                    }
                }
                return .success(r)
            } catch { return .failure(error) }
        }
        let outcome = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        gifProgress = nil
        switch outcome {
        case .success(let r): gifResult = r
        case .failure(let e): gifError = e is CancellationError ? "Conversion annulée." : e.localizedDescription
        }
    }

    private static func temporaryVideoURL() -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchyGif", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(UUID().uuidString + ".mp4")
    }

    private static func gifDestination(for date: Date, settings: RecorderSettings) -> URL {
        let name = GifPlan.gifName(forVideoNamed: RecorderOutput.fileName(for: date))
        return RecorderOutput.uniqueURL(in: settings.outputFolder(), name: name)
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

    private func failScreen(_ issue: ScreenIssue) {
        openedSettings = false
        fail(RecorderErrorText.permissionGuide)
        screenIssue = issue
    }

    func openScreenSettings() {
        openedSettings = true
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Retour dans l'app après un passage par Réglages : détecte l'autorisation, ou le besoin de relancer.
    private func recheckScreenPermission() {
        guard case .failed = state, screenIssue != nil else { return }
        if RecorderPermissions.screenGranted {
            screenIssue = .granted
            state = .failed("Autorisation détectée. Tu peux relancer l'enregistrement.")
        } else if openedSettings {
            screenIssue = .needsRestart
            state = .failed(RecorderErrorText.restartNeeded)
        }
    }

    func relaunchApp() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    /// Bouton « Réessayer » / « Enregistrer » de la vue d'échec.
    func retryAfterFailure() {
        let gif = gifOnly
        dismissResult()
        Task { await begin(gifOnly: gif) }
    }

    private func fail(_ message: String) {
        screenIssue = nil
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
        guard Defaults[.islandEnabled] else {
            // Pas de notch pour montrer le résultat : le fichier s'affiche dans le Finder.
            if let url = RecorderModule.shared.finishedURL {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else if case .failed(let message) = RecorderModule.shared.state {
                showAlertWithoutIsland(message)
            }
            return
        }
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
