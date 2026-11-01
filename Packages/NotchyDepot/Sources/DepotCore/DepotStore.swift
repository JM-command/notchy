import Foundation

public enum DepotError: Error, Equatable {
    case sourceMissing
    case emptyContent
}

/// Dépôt temporaire : copie chaque élément dans `<racine>/<uuid>/` et garde l'historique dans `<racine>/depot.json`.
/// Non thread-safe : l'appelant l'utilise depuis un seul acteur (le principal côté app).
public final class DepotStore {
    public static let defaultSizeLimit: Int64 = 2 * 1024 * 1024 * 1024

    public let root: URL
    public private(set) var items: [DepotItem] = []   // du plus récent au plus ancien
    private let fm: FileManager
    private let now: () -> Date

    public init(root: URL, fileManager: FileManager = .default, now: @escaping () -> Date = Date.init) {
        self.root = root
        self.fm = fileManager
        self.now = now
    }

    public static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Notchy/Depot", isDirectory: true)
    }

    private var indexURL: URL { root.appendingPathComponent("depot.json") }

    public func folder(for item: DepotItem) -> URL {
        root.appendingPathComponent(item.id.uuidString, isDirectory: true)
    }

    public func fileURL(for item: DepotItem) -> URL {
        folder(for: item).appendingPathComponent(item.fileName)
    }

    public var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }

    public func isOverLimit(_ limit: Int64 = DepotStore.defaultSizeLimit) -> Bool { totalSize > limit }

    // MARK: Persistance

    /// Relit l'index. Un JSON illisible repart à vide ; un élément dont le fichier a disparu est écarté.
    public func load() {
        guard let data = try? Data(contentsOf: indexURL) else { items = []; return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = (try? decoder.decode([DepotItem].self, from: data)) ?? []
        items = decoded
            .filter { fm.fileExists(atPath: fileURL(for: $0).path) }
            .sorted { $0.addedAt > $1.addedAt }
        if items.count != decoded.count { save() }
    }

    public func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(items) else { return }
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        try? data.write(to: indexURL, options: .atomic)
    }

    // MARK: Ajout

    /// Copie un fichier ou un dossier. L'original n'est jamais touché ni référencé.
    @discardableResult
    public func addFile(copying source: URL) throws -> DepotItem {
        guard fm.fileExists(atPath: source.path) else { throw DepotError.sourceMissing }
        let name = DepotNaming.sanitize(source.lastPathComponent)
        let item = DepotItem(fileName: name, kind: Self.kind(forFileNamed: name), size: 0, addedAt: now())
        try fm.createDirectory(at: folder(for: item), withIntermediateDirectories: true)
        do {
            try fm.copyItem(at: source, to: fileURL(for: item))
        } catch {
            try? fm.removeItem(at: folder(for: item))
            throw error
        }
        return register(item)
    }

    @discardableResult
    public func addText(_ text: String) throws -> DepotItem {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DepotError.emptyContent }
        return try addData(Data(text.utf8), fileName: DepotNaming.textFileName(for: text), kind: .text)
    }

    /// Image reçue sans fichier : enregistrée en `.png` (les données doivent déjà être du PNG).
    @discardableResult
    public func addImage(pngData: Data, suggestedName: String? = nil) throws -> DepotItem {
        let base = suggestedName.map { ($0 as NSString).deletingPathExtension } ?? ""
        let name = DepotNaming.sanitize(base, fallback: "Image") + ".png"
        return try addData(pngData, fileName: name, kind: .image)
    }

    private func addData(_ data: Data, fileName: String, kind: DepotKind) throws -> DepotItem {
        guard !data.isEmpty else { throw DepotError.emptyContent }
        let item = DepotItem(fileName: fileName, kind: kind, size: 0, addedAt: now())
        try fm.createDirectory(at: folder(for: item), withIntermediateDirectories: true)
        do {
            try data.write(to: fileURL(for: item), options: .atomic)
        } catch {
            try? fm.removeItem(at: folder(for: item))
            throw error
        }
        return register(item)
    }

    private func register(_ added: DepotItem) -> DepotItem {
        var item = added
        item.size = Self.size(of: fileURL(for: item), fm: fm)
        items.insert(item, at: 0)
        save()
        return item
    }

    // MARK: Retrait et purge

    public func remove(_ id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        try? fm.removeItem(at: folder(for: item))
        items.removeAll { $0.id == id }
        save()
    }

    public func clear() {
        items.forEach { try? fm.removeItem(at: folder(for: $0)) }
        items.removeAll()
        save()
    }

    /// Supprime les éléments plus vieux que la durée choisie. Renvoie les éléments retirés.
    @discardableResult
    public func purge(retention: DepotRetention) -> [DepotItem] {
        guard let interval = retention.interval else { return [] }
        let limit = now().addingTimeInterval(-interval)
        let expired = items.filter { $0.addedAt < limit }
        guard !expired.isEmpty else { return [] }
        expired.forEach { try? fm.removeItem(at: folder(for: $0)) }
        items.removeAll { $0.addedAt < limit }
        save()
        return expired
    }

    /// Dossiers présents sur le disque mais absents de l'index (copie interrompue) : supprimés.
    public func removeOrphans() {
        let known = Set(items.map { $0.id.uuidString })
        let entries = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for url in entries where UUID(uuidString: url.lastPathComponent) != nil && !known.contains(url.lastPathComponent) {
            try? fm.removeItem(at: url)
        }
    }

    // MARK: Utilitaires

    static func kind(forFileNamed name: String) -> DepotKind {
        let ext = (name as NSString).pathExtension.lowercased()
        return ["png", "jpg", "jpeg", "gif", "heic", "webp", "tiff", "bmp"].contains(ext) ? .image : .file
    }

    static func size(of url: URL, fm: FileManager) -> Int64 {
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        guard isDir.boolValue else {
            return ((try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
        }
        var total: Int64 = 0
        let walker = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        while let file = walker?.nextObject() as? URL {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
        }
        return total
    }
}
