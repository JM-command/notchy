//
//  DepotController.swift
//  Notchy
//
//  Module Dépôt : étagère temporaire. Copie chaque élément déposé dans le dossier de Notchy,
//  garde l'historique et purge les éléments périmés. Aucun envoi réseau, aucun log du contenu.
//  Chargement des NSItemProvider inspiré du Shelf de Boring Notch (GPL-3.0).
//

import AppKit
import Combine
import Defaults
import DepotCore
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class DepotController: ObservableObject {
    static let shared = DepotController()

    @Published private(set) var items: [DepotItem] = []
    @Published private(set) var thumbnails: [UUID: NSImage] = [:]
    @Published var selection: Set<UUID> = []
    @Published var isTargeted = false
    @Published var lastError: String?
    /// Vrai pendant un glisser sortant : un lâcher sur la notch ne doit pas ré-importer les éléments.
    var isDraggingOut = false

    private let store: DepotStore
    private var purgeTimer: Timer?
    private var retentionObserver: AnyCancellable?
    private var started = false
    /// Élément retiré mais récupérable pendant 5 s : masqué, supprimé du disque ensuite.
    @Published private(set) var pendingRemoval: DepotItem?
    private var removalTask: Task<Void, Never>?

    init(store: DepotStore = DepotStore(root: DepotController.storeRoot())) {
        self.store = store
    }

    nonisolated private static func storeRoot() -> URL {
        #if DEBUG
        // Les captures de test n'utilisent pas le vrai dépôt.
        if let path = ProcessInfo.processInfo.environment["NOTCHY_DEPOT_ROOT"] { return URL(fileURLWithPath: path, isDirectory: true) }
        if DemoMode.isOn { return DemoMode.scratchRoot.appendingPathComponent("depot", isDirectory: true) }
        #endif
        return DepotStore.defaultRoot()
    }

    var totalSize: Int64 { store.totalSize }
    var isOverLimit: Bool { store.isOverLimit() }
    var folderURL: URL { store.root }

    // MARK: Cycle de vie

    func start() {
        guard !started else { return }
        started = true
        store.load()
        store.removeOrphans()
        purge()
        publish()
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 86_400, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.purge() }
        }
        retentionObserver = Defaults.publisher(.depotRetentionDays, options: [])
            .sink { [weak self] _ in Task { @MainActor in self?.purge() } }
    }

    func stop() {
        started = false
        finalizeRemoval()
        purgeTimer?.invalidate()
        purgeTimer = nil
        retentionObserver = nil
    }

    var retention: DepotRetention { DepotRetention(rawValue: Defaults[.depotRetentionDays]) ?? .sevenDays }

    func purge() {
        guard !store.purge(retention: retention).isEmpty else { return }
        publish()
    }

    private func publish() {
        items = store.items.filter { $0.id != pendingRemoval?.id }
        let ids = Set(items.map(\.id))
        selection.formIntersection(ids)
        thumbnails = thumbnails.filter { ids.contains($0.key) }
    }

    // MARK: Ajout

    func ingest(_ providers: [NSItemProvider]) {
        guard !isDraggingOut else { return }
        Task { [weak self] in
            for provider in providers {
                await self?.ingest(provider)
            }
        }
    }

    private func ingest(_ provider: NSItemProvider) async {
        do {
            if let url = await provider.fileURL() {
                try store.addFile(copying: url)
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
                      let data = await provider.data(for: UTType.image.identifier),
                      let png = Self.pngData(from: data) {
                try store.addImage(pngData: png, suggestedName: provider.suggestedName)
            } else if let text = await provider.text() {
                try store.addText(text)
            } else {
                lastError = "Élément non pris en charge."
                return
            }
            lastError = nil
            publish()
        } catch {
            lastError = "Copie impossible : \(error.localizedDescription)"
        }
    }

    private static func pngData(from data: Data) -> Data? {
        guard let rep = NSBitmapImageRep(data: data) ?? NSImage(data: data).flatMap({ $0.tiffRepresentation }).flatMap({ NSBitmapImageRep(data: $0) })
        else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: Actions

    func url(for item: DepotItem) -> URL { store.fileURL(for: item) }

    func open(_ item: DepotItem) { NSWorkspace.shared.open(url(for: item)) }

    func reveal(_ item: DepotItem) { NSWorkspace.shared.activateFileViewerSelecting([url(for: item)]) }

    func copyPaths(_ items: [DepotItem]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(items.map { url(for: $0).path }.joined(separator: "\n"), forType: .string)
    }

    func remove(_ items: [DepotItem]) {
        items.forEach { store.remove($0.id) }
        publish()
    }

    /// Retire une seule copie (jamais l'original), annulable pendant 5 s.
    func removeWithUndo(_ item: DepotItem) {
        finalizeRemoval()
        pendingRemoval = item
        selection.remove(item.id)
        publish()
        removalTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.finalizeRemoval()
        }
    }

    func undoRemoval() {
        removalTask?.cancel()
        removalTask = nil
        pendingRemoval = nil
        publish()
    }

    private func finalizeRemoval() {
        removalTask?.cancel()
        removalTask = nil
        guard let item = pendingRemoval else { return }
        pendingRemoval = nil
        store.remove(item.id)
        publish()
    }

    func clearAll() {
        finalizeRemoval()
        store.clear()
        publish()
    }

    func openFolder() {
        try? FileManager.default.createDirectory(at: store.root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.root)
    }

    // MARK: Sélection

    /// Éléments concernés par une action sur `item` : toute la sélection si `item` en fait partie.
    func targets(for item: DepotItem) -> [DepotItem] {
        selection.contains(item.id) ? items.filter { selection.contains($0.id) } : [item]
    }

    func mouseDown(on item: DepotItem, extend: Bool) {
        if extend {
            if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
        } else if !selection.contains(item.id) {
            selection = [item.id]
        }
    }

    func mouseUpWithoutDrag(on item: DepotItem, extend: Bool) {
        if !extend { selection = [item.id] }
    }

    // MARK: Miniatures

    func thumbnail(for item: DepotItem) -> NSImage {
        thumbnails[item.id] ?? NSWorkspace.shared.icon(forFile: url(for: item).path)
    }

    func loadThumbnail(for item: DepotItem) async {
        guard thumbnails[item.id] == nil, item.kind != .text else { return }
        let request = QLThumbnailGenerator.Request(
            fileAt: url(for: item), size: CGSize(width: 96, height: 96),
            scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
            thumbnails[item.id] = rep.nsImage
        }
    }
}

// MARK: - Lecture des NSItemProvider

private extension NSItemProvider {
    func fileURL() async -> URL? {
        guard hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let url = item as? URL, url.isFileURL {
                    continuation.resume(returning: url)
                } else if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    func data(for typeIdentifier: String) async -> Data? {
        await withCheckedContinuation { continuation in
            loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    /// Texte brut, ou adresse web enregistrée comme texte.
    func text() async -> String? {
        for type in [UTType.utf8PlainText, .plainText, .url] where hasItemConformingToTypeIdentifier(type.identifier) {
            let value: String? = await withCheckedContinuation { continuation in
                loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                    switch item {
                    case let text as String: continuation.resume(returning: text)
                    case let url as URL: continuation.resume(returning: url.absoluteString)
                    case let data as Data: continuation.resume(returning: String(data: data, encoding: .utf8))
                    default: continuation.resume(returning: nil)
                    }
                }
            }
            if let value, !value.isEmpty { return value }
        }
        return nil
    }
}
