import Foundation

public struct CaptureSettings: Codable, Equatable, Sendable {
    public var format: CaptureFormat
    /// Dossier choisi par l'utilisateur ; nil = `~/Pictures/Notchy`.
    public var customFolderPath: String?
    /// Qualité JPEG, 0.5 à 1.
    public var jpegQuality: Double

    public static let defaultFolderName = "Notchy"

    public init(format: CaptureFormat = .png, customFolderPath: String? = nil, jpegQuality: Double = 0.9) {
        self.format = format
        self.customFolderPath = customFolderPath
        self.jpegQuality = jpegQuality
    }

    public func clamped() -> CaptureSettings {
        var copy = self
        copy.jpegQuality = min(1, max(0.5, jpegQuality.isFinite ? jpegQuality : 0.9))
        if let path = copy.customFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty {
            copy.customFolderPath = path
        } else {
            copy.customFolderPath = nil
        }
        return copy
    }

    /// Dossier de sortie : le dossier choisi (`~` accepté), sinon `~/Pictures/Notchy`.
    public func outputFolder(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if let path = clamped().customFolderPath {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return home.appendingPathComponent("Pictures", isDirectory: true)
            .appendingPathComponent(Self.defaultFolderName, isDirectory: true)
    }
}
