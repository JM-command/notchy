//
//  CaptureModule.swift
//  Notchy
//
//  Module Capture (phase 1) : capture de zone et OCR, résultat dans l'onglet Capture de la notch.
//  Le flux de capture s'inspire de macshot (GPL-3.0, sw33tLie), réécrit pour Notchy.
//  Rien ne quitte la machine : pas d'envoi réseau, pas de journal du contenu reconnu.
//

import AppKit
import CaptureCore
import CaptureKit
import Defaults
import KeyboardShortcuts
import SwiftUI

struct CaptureItem: Identifiable {
    let id = UUID()
    let date: Date
    var image: NSImage
    let pixelSize: CGSize
    /// Copie temporaire, nécessaire au glisser sortant et à l'envoi au Dépôt.
    var fileURL: URL
    var ocrText: String?
    var ocrRunning = false
    var savedURL: URL?
    var maskRunning = false
    /// Nombre de zones noircies, nil tant que le masquage n'a pas été lancé.
    var maskedCount: Int?
}

@MainActor
final class CaptureModule: ObservableObject {
    static let shared = CaptureModule()
    static let maxItems = 6

    enum Mode { case image, text }

    @Published private(set) var items: [CaptureItem] = []
    @Published private(set) var isSelecting = false
    @Published private(set) var isScrolling = false
    @Published private(set) var notice: String?
    @Published var settings: CaptureSettings {
        didSet {
            let clean = settings.clamped()
            if clean != settings { settings = clean; return }
            Defaults[.captureSettingsData] = try? JSONEncoder().encode(settings)
        }
    }
    /// Appelé quand un résultat est prêt : ouvre la notch sur l'onglet Capture.
    var onResult: (() -> Void)?

    private let overlay = SelectionOverlay()
    private var scrollSession: ScrollCaptureSession?
    private var started = false

    private init() {
        var loaded = CaptureSettings()
        if let data = Defaults[.captureSettingsData], let decoded = try? JSONDecoder().decode(CaptureSettings.self, from: data) {
            loaded = decoded.clamped()
        }
        settings = loaded
    }

    // MARK: Cycle de vie

    func start() {
        guard !started else { return }
        started = true
        Self.clearTemp()
        KeyboardShortcuts.onKeyDown(for: .captureArea) { [weak self] in
            Task { @MainActor in self?.run(.image) }
        }
        KeyboardShortcuts.onKeyDown(for: .captureFullscreen) { [weak self] in
            Task { @MainActor in self?.runFullscreen() }
        }
        KeyboardShortcuts.onKeyDown(for: .captureText) { [weak self] in
            Task { @MainActor in self?.run(.text) }
        }
        KeyboardShortcuts.onKeyDown(for: .captureScroll) { [weak self] in
            Task { @MainActor in self?.runScroll() }
        }
        // Entrée et Échap ne sont réservés que le temps d'une capture défilante.
        KeyboardShortcuts.onKeyDown(for: .scrollFinish) { [weak self] in
            Task { @MainActor in self?.scrollSession?.finish() }
        }
        KeyboardShortcuts.onKeyDown(for: .scrollCancel) { [weak self] in
            Task { @MainActor in self?.scrollSession?.cancel() }
        }
        KeyboardShortcuts.disable(.scrollFinish, .scrollCancel)
        KeyboardShortcuts.onKeyDown(for: .captureCancel) { [weak self] in
            Task { @MainActor in self?.overlay.cancel() }
        }
        KeyboardShortcuts.disable(.captureCancel)
    }

    func stop() {
        guard started else { return }
        started = false
        overlay.cancel()
        scrollSession?.cancel()
        KeyboardShortcuts.disable(.captureArea, .captureFullscreen, .captureText, .captureScroll, .scrollFinish, .scrollCancel, .captureCancel)
        items = []
        Self.clearTemp()
    }

    // MARK: Capture

    func run(_ mode: Mode) {
        guard started, !isSelecting else { return }
        isSelecting = true
        notice = nil
        KeyboardShortcuts.enable(.captureCancel)
        Task {
            defer { isSelecting = false; KeyboardShortcuts.disable(.captureCancel) }
            let picked = await overlay.select()
            KeyboardShortcuts.disable(.captureCancel)
            guard let selection = picked else { return }
            do {
                // L'overlay est retiré avant la capture ; il est de toute façon exclu (sharingType none).
                try? await Task.sleep(for: .milliseconds(80))
                let image = try await ScreenGrabber.grab(viewRect: selection.rect, on: selection.screen)
                await ingest(image, mode: mode)
            } catch {
                notice = error.localizedDescription
                onResult?()
            }
        }
    }

    /// Plein écran : l'écran sous le pointeur, sans sélection.
    func runFullscreen() {
        guard started, !isSelecting else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        notice = nil
        Task {
            do {
                let image = try await ScreenGrabber.grab(viewRect: CGRect(origin: .zero, size: screen.frame.size), on: screen)
                await ingest(image, mode: .image)
            } catch {
                notice = error.localizedDescription
                onResult?()
            }
        }
    }

    /// Capture défilante : zone, puis défilement libre. Entrée termine, Échap annule.
    func runScroll() {
        guard started, !isSelecting, !isScrolling else { return }
        isSelecting = true
        notice = nil
        Task {
            let selection = await overlay.select()
            isSelecting = false
            guard let selection else { return }
            // Laisse partir le voile de sélection avant la première image.
            try? await Task.sleep(for: .milliseconds(120))
            beginScroll(selection)
        }
    }

    private func beginScroll(_ selection: AreaSelection) {
        guard ScreenGrabber.hasPermission else {
            _ = CGRequestScreenCaptureAccess()
            notice = ScreenGrabber.Failure.permissionDenied.localizedDescription
            onResult?()
            return
        }
        let session = ScrollCaptureSession(selection: selection)
        session.onFinish = { [weak self] image in
            guard let self else { return }
            KeyboardShortcuts.disable(.scrollFinish, .scrollCancel)
            self.scrollSession = nil
            self.isScrolling = false
            guard let image else { self.notice = "Capture défilante annulée."; return }
            Task { await self.ingest(image, mode: .image) }
        }
        scrollSession = session
        isScrolling = true
        KeyboardShortcuts.enable(.scrollFinish, .scrollCancel)
        session.start()
    }

    /// Reçoit une image capturée (ou fournie par un test) : fichier temporaire, presse-papiers, OCR si demandé.
    func ingest(_ cgImage: CGImage, mode: Mode) async {
        guard let url = writeTemp(cgImage) else {
            notice = "Impossible d'écrire la capture."
            onResult?()
            return
        }
        let size = CGSize(width: cgImage.width, height: cgImage.height)
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        var item = CaptureItem(
            date: Date(),
            image: NSImage(cgImage: cgImage, size: NSSize(width: size.width / scale, height: size.height / scale)),
            pixelSize: size, fileURL: url)
        var copies = mode == .image
        #if DEBUG
        if DemoMode.isOn { copies = false }  // ne touche pas au presse-papiers de l'utilisateur
        #endif
        if copies { copyImage(at: url) }
        items.insert(item, at: 0)
        if items.count > Self.maxItems {
            items.suffix(from: Self.maxItems).forEach { try? FileManager.default.removeItem(at: $0.fileURL) }
            items.removeLast(items.count - Self.maxItems)
        }
        onResult?()
        if mode == .text {
            item = items[0]
            await recognize(item.id, copy: true)
        }
    }

    // MARK: OCR

    func recognize(_ id: CaptureItem.ID, copy: Bool) async {
        guard let index = items.firstIndex(where: { $0.id == id }),
              let cg = items[index].image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        items[index].ocrRunning = true
        do {
            let text = try await TextRecognizer.recognize(cg)
            update(id) { $0.ocrText = text; $0.ocrRunning = false }
            if copy { copyText(text) }
            notice = copy ? "Texte copié." : nil
        } catch TextRecognizer.Failure.noText {
            update(id) { $0.ocrRunning = false }
            notice = "Aucun texte reconnu."
        } catch {
            update(id) { $0.ocrRunning = false }
            notice = "Reconnaissance du texte trop longue, réessaie sur une zone plus petite."
        }
    }

    private func update(_ id: CaptureItem.ID, _ change: (inout CaptureItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
    }

    // MARK: Masquage des données sensibles

    /// Détecte e-mails, téléphones, IBAN et clés dans l'image (OCR avec positions), les noircit, puis remplace
    /// l'image, le fichier temporaire, le presse-papiers et le texte lu. Une copie ou un enregistrement ultérieur
    /// ne contient plus rien de sensible.
    func maskSensitive(_ id: CaptureItem.ID) async {
        guard let index = items.firstIndex(where: { $0.id == id }), !items[index].maskRunning,
              let cg = items[index].image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        items[index].maskRunning = true
        defer { update(id) { $0.maskRunning = false } }
        do {
            let regions = try await TextRecognizer.findSensitive(in: cg)
            guard !regions.isEmpty else {
                update(id) { $0.maskedCount = 0 }
                notice = "Rien de sensible détecté."
                return
            }
            guard let masked = ImageMasker.blackout(cg, rects: regions.map(\.rect)), let url = writeTemp(masked) else {
                notice = "Masquage impossible."
                return
            }
            let size = items.first { $0.id == id }?.image.size ?? NSSize(width: cg.width, height: cg.height)
            let old = items.first { $0.id == id }?.fileURL
            update(id) {
                $0.image = NSImage(cgImage: masked, size: size)
                $0.fileURL = url
                $0.maskedCount = regions.count
                $0.savedURL = nil
                if let text = $0.ocrText { $0.ocrText = PIIDetector.redact(text) }
            }
            if let old { try? FileManager.default.removeItem(at: old) }
            copyImage(at: url)
            notice = regions.count == 1 ? "1 zone masquée, image copiée." : "\(regions.count) zones masquées, image copiée."
        } catch {
            notice = "Détection trop longue, réessaie sur une zone plus petite."
        }
    }

    // MARK: Actions

    func copyImage(of item: CaptureItem) { copyImage(at: item.fileURL); notice = "Image copiée." }

    func copyText(of item: CaptureItem) {
        guard let text = item.ocrText else { return }
        copyText(text)
        notice = "Texte copié."
    }

    func save(_ item: CaptureItem) {
        let folder = settings.outputFolder()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            let name = CaptureNaming.unique(CaptureNaming.fileName(date: item.date, format: settings.format), existing: existing)
            let destination = folder.appendingPathComponent(name)
            guard let cg = item.image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let data = ImageEncoder.data(for: cg, format: settings.format, quality: settings.jpegQuality)
            else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: destination, options: .atomic)
            update(item.id) { $0.savedURL = destination }
            notice = "Enregistré : \(name)"
        } catch {
            notice = "Enregistrement impossible : \(error.localizedDescription)"
        }
    }

    func revealSaved(_ item: CaptureItem) {
        guard let url = item.savedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func sendToDepot(_ item: CaptureItem) {
        guard let provider = NSItemProvider(contentsOf: item.fileURL) else { return }
        DepotController.shared.ingest([provider])
        notice = "Envoyé au Dépôt."
    }

    func remove(_ item: CaptureItem) {
        try? FileManager.default.removeItem(at: item.fileURL)
        items.removeAll { $0.id == item.id }
    }

    func openOutputFolder() {
        let folder = settings.outputFolder()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    // MARK: Presse-papiers et fichiers

    private func copyImage(at url: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(data, forType: NSPasteboard.PasteboardType(settings.format.utTypeIdentifier))
        // Une image PNG/JPEG seule n'est pas lue par toutes les apps : le TIFF l'est partout.
        if let tiff = NSImage(data: data)?.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
    }

    private func copyText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private static var tempFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("NotchyCapture", isDirectory: true)
    }

    private static func clearTemp() { try? FileManager.default.removeItem(at: tempFolder) }

    private func writeTemp(_ image: CGImage) -> URL? {
        guard let data = ImageEncoder.data(for: image, format: settings.format, quality: settings.jpegQuality) else { return nil }
        do {
            try FileManager.default.createDirectory(at: Self.tempFolder, withIntermediateDirectories: true)
            let name = CaptureNaming.fileName(date: Date(), format: settings.format)
            let url = Self.tempFolder.appendingPathComponent(UUID().uuidString.prefix(8) + " " + name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

#if DEBUG
extension CaptureModule {
    /// Longue page de texte numéroté, découpée en fenêtres qui se recouvrent puis réassemblée avec le vrai
    /// `ScrollStitcher`. Vérifie le pipeline sans permission d'écran ni défilement réel.
    static func demoScrollImage() -> CGImage? {
        let width = 700, windowHeight = 360, step = 140, windows = 6
        let pageHeight = windowHeight + step * (windows - 1)
        let text = (1...40).map { "Ligne \($0) : défilement de démonstration Notchy" }.joined(separator: "\n")
        let page = NSImage(size: CGSize(width: width, height: pageHeight), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            (text as NSString).draw(in: rect.insetBy(dx: 20, dy: 4), withAttributes: [
                .font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.black,
                .paragraphStyle: { let p = NSMutableParagraphStyle(); p.minimumLineHeight = 22; p.maximumLineHeight = 22; return p }(),
            ])
            return true
        }
        guard let full = page.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        func crop(_ top: Int) -> CGImage? {
            full.cropping(to: CGRect(x: 0, y: top, width: full.width, height: windowHeight))
        }
        guard let first = crop(0) else { return nil }
        let stitcher = ScrollStitcher(firstFrame: first)
        for i in 1..<windows { if let frame = crop(i * step) { stitcher.add(frame) } }
        return stitcher.finish()
    }

    /// Image synthétique avec du texte noir sur blanc, pour tester l'OCR sans permission d'écran.
    static func demoImage(text: String, fontSize: CGFloat = 56) -> CGImage? {
        let size = CGSize(width: 900, height: 300)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            (text as NSString).draw(in: rect.insetBy(dx: 30, dy: 30), withAttributes: [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold), .foregroundColor: NSColor.black,
            ])
            return true
        }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
#endif
