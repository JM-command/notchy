import Foundation

public enum DepotKind: String, Codable, Sendable {
    case file, image, text
}

/// Un élément du dépôt. Le fichier copié vit dans `<racine>/<id>/<fileName>`.
public struct DepotItem: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var fileName: String
    public var kind: DepotKind
    public var size: Int64
    public var addedAt: Date

    public init(id: UUID = UUID(), fileName: String, kind: DepotKind, size: Int64, addedAt: Date) {
        self.id = id
        self.fileName = fileName
        self.kind = kind
        self.size = size
        self.addedAt = addedAt
    }
}

/// Durée de conservation. `rawValue` = nombre de jours, 0 = jamais de purge.
public enum DepotRetention: Int, CaseIterable, Identifiable, Sendable {
    case threeDays = 3, sevenDays = 7, thirtyDays = 30, never = 0

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .threeDays: return "3 jours"
        case .sevenDays: return "7 jours"
        case .thirtyDays: return "30 jours"
        case .never: return "Jamais"
        }
    }

    public var interval: TimeInterval? { self == .never ? nil : TimeInterval(rawValue) * 86_400 }
}
