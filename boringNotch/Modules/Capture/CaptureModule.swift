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
    let image: NSImage
    let pixelSize: CGSize
    /// Copie temporaire, nécessaire au glisser sortant et à l'envoi au Dépôt.
    let fileURL: URL
    var ocrText: String?
    var ocrRunning = false
    var savedURL: URL?
}

@MainActor
final class CaptureModule: ObservableObject {
    static let shared = CaptureModule()
    static let maxItems = 6

    enum Mode { case image, text }

    @Published private(set) var items: [CaptureItem] = []
    @Published private(set) var isSelecting = false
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
        KeyboardShortcuts.onKeyDown(for: .captureText) { [weak self] in
            Task { @MainActor in self?.run(.text) }
        }
    }

    func stop() {
        guard started else { return }
        started = false
        overlay.cancel()
        KeyboardShortcuts.disable(.captureArea, .captureText)
        items = []
        Self.clearTemp()
    }

    // MARK: Capture

    func run(_ mode: Mode) {
        guard started, !isSelecting else { return }
        isSelecting = true
        notice = nil
        Task {
            defer { isSelecting = false }
            guard let selection = await overlay.select() else { return }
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
        if mode == .image { copyImage(at: url) }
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
    /// Image synthétique avec du texte noir sur blanc, pour tester l'OCR sans permission d'écran.
    static func demoImage(text: String) -> CGImage? {
        let size = CGSize(width: 900, height: 300)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            (text as NSString).draw(in: rect.insetBy(dx: 30, dy: 30), withAttributes: [
                .font: NSFont.systemFont(ofSize: 56, weight: .semibold), .foregroundColor: NSColor.black,
            ])
            return true
        }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
#endif
