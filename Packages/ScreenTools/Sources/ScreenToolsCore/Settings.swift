import Foundation

public struct SpotlightSettings: Codable, Equatable, Sendable {
    public var radius = 120.0
    public var opacity = 0.6
    /// Largeur du bord adouci, en points.
    public var feather = 40.0
    public init() {}
}

public struct ZoomSettings: Codable, Equatable, Sendable {
    public var factor = 2.0
    public var lensSize = 320.0
    public var circular = true
    public var framesPerSecond = 60
    public init() {}
}

public struct DrawSettings: Codable, Equatable, Sendable {
    public var kind: DrawKind = .pen
    public var color: RGBA = .red
    public var lineWidth = 4.0
    public static let widthPresets = [2.0, 4.0, 8.0, 14.0]
    public init() {}
}

public struct ScreenToolsSettings: Codable, Equatable, Sendable {
    public var spotlight = SpotlightSettings()
    public var zoom = ZoomSettings()
    public var draw = DrawSettings()
    public var hotkeys = HotkeyConfig.default
    public init() {}

    /// Ramène chaque valeur dans une plage utilisable.
    public func clamped() -> ScreenToolsSettings {
        var s = self
        s.spotlight.radius = min(max(s.spotlight.radius, 30), 600)
        s.spotlight.opacity = min(max(s.spotlight.opacity, 0.05), 0.95)
        s.spotlight.feather = min(max(s.spotlight.feather, 0), s.spotlight.radius)
        s.zoom.factor = ZoomGeometry.clampFactor(s.zoom.factor)
        s.zoom.lensSize = min(max(s.zoom.lensSize, 120), 800)
        s.zoom.framesPerSecond = min(max(s.zoom.framesPerSecond, 15), 60)
        s.draw.lineWidth = min(max(s.draw.lineWidth, 1), 40)
        return s
    }
}
