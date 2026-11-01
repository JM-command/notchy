import Foundation

public enum CaptureFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    case png, jpeg

    public var id: String { rawValue }
    public var fileExtension: String { self == .png ? "png" : "jpg" }
    public var utTypeIdentifier: String { self == .png ? "public.png" : "public.jpeg" }
    public var title: String { self == .png ? "PNG" : "JPEG" }
}
