import Foundation

// Tous les réglages se décodent champ par champ avec une valeur par défaut :
// un JSON enregistré par une version plus ancienne reste lisible.

public struct SpotlightSettings: Codable, Equatable, Sendable {
    public var radius = 120.0
    public var opacity = 0.6
    /// Largeur du bord adouci, en points.
    public var feather = 40.0
    public var color: RGBA = .black
    public var shape: ShapeKind = .circle
    public init() {}

    private enum CodingKeys: String, CodingKey { case radius, opacity, feather, color, shape }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        radius = try c.decodeIfPresent(Double.self, forKey: .radius) ?? radius
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? opacity
        feather = try c.decodeIfPresent(Double.self, forKey: .feather) ?? feather
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? color
        shape = try c.decodeIfPresent(ShapeKind.self, forKey: .shape) ?? shape
    }
}

public struct ZoomSettings: Codable, Equatable, Sendable {
    public var factor = 2.0
    public var lensSize = 320.0
    public var shape: ShapeKind = .circle
    public var borderColor: RGBA = .white
    public var borderWidth = 3.0
    /// Pas du facteur par cran de molette (Option + molette).
    public var wheelStep = 0.25
    public var framesPerSecond = 60
    public init() {}

    private enum CodingKeys: String, CodingKey {
        case factor, lensSize, shape, borderColor, borderWidth, wheelStep, framesPerSecond
        case circular   // ancien format
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        factor = try c.decodeIfPresent(Double.self, forKey: .factor) ?? factor
        lensSize = try c.decodeIfPresent(Double.self, forKey: .lensSize) ?? lensSize
        if let s = try c.decodeIfPresent(ShapeKind.self, forKey: .shape) {
            shape = s
        } else if let circular = try c.decodeIfPresent(Bool.self, forKey: .circular) {
            shape = circular ? .circle : .squircle
        }
        borderColor = try c.decodeIfPresent(RGBA.self, forKey: .borderColor) ?? borderColor
        borderWidth = try c.decodeIfPresent(Double.self, forKey: .borderWidth) ?? borderWidth
        wheelStep = try c.decodeIfPresent(Double.self, forKey: .wheelStep) ?? wheelStep
        framesPerSecond = try c.decodeIfPresent(Int.self, forKey: .framesPerSecond) ?? framesPerSecond
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(factor, forKey: .factor); try c.encode(lensSize, forKey: .lensSize)
        try c.encode(shape, forKey: .shape); try c.encode(borderColor, forKey: .borderColor)
        try c.encode(borderWidth, forKey: .borderWidth); try c.encode(wheelStep, forKey: .wheelStep)
        try c.encode(framesPerSecond, forKey: .framesPerSecond)
    }
}

/// Mise en évidence du curseur (halo qui suit la souris, anneau au clic).
public struct HighlightSettings: Codable, Equatable, Sendable {
    public var shape: ShapeKind = .circle
    public var size = 70.0
    public var opacity = 0.35
    public var color: RGBA = .yellow
    /// Halo visible seulement pendant un clic.
    public var showOnlyOnClick = false
    /// Anneau qui s'élargit à chaque clic.
    public var clickAnimation = true
    public init() {}

    private enum CodingKeys: String, CodingKey { case shape, size, opacity, color, showOnlyOnClick, clickAnimation }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        shape = try c.decodeIfPresent(ShapeKind.self, forKey: .shape) ?? shape
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? size
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? opacity
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? color
        showOnlyOnClick = try c.decodeIfPresent(Bool.self, forKey: .showOnlyOnClick) ?? showOnlyOnClick
        clickAnimation = try c.decodeIfPresent(Bool.self, forKey: .clickAnimation) ?? clickAnimation
    }
}

public struct DrawSettings: Codable, Equatable, Sendable {
    public var kind: DrawKind = .pen
    public var color: RGBA = .red
    public var lineWidth = 4.0
    /// Opacité du trait (le surligneur garde son alpha propre).
    public var opacity = 1.0
    /// Rectangle et ellipse remplis (Option force le remplissage pendant le tracé).
    public var filled = false
    /// Cinq couleurs favorites, touches 1 à 5.
    public var favorites: [RGBA] = RGBA.defaultFavorites
    public var fontSize = 40.0
    public var whiteboardColor: RGBA = .navy
    /// Efface tout N secondes après le dernier trait ; 0 = désactivé.
    public var autoEraseSeconds = 0.0
    public static let widthPresets = [2.0, 4.0, 8.0, 14.0]
    public init() {}

    private enum CodingKeys: String, CodingKey {
        case kind, color, lineWidth, opacity, filled, favorites, fontSize, whiteboardColor, autoEraseSeconds
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(DrawKind.self, forKey: .kind) ?? kind
        color = try c.decodeIfPresent(RGBA.self, forKey: .color) ?? color
        lineWidth = try c.decodeIfPresent(Double.self, forKey: .lineWidth) ?? lineWidth
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? opacity
        filled = try c.decodeIfPresent(Bool.self, forKey: .filled) ?? filled
        favorites = try c.decodeIfPresent([RGBA].self, forKey: .favorites) ?? favorites
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? fontSize
        whiteboardColor = try c.decodeIfPresent(RGBA.self, forKey: .whiteboardColor) ?? whiteboardColor
        autoEraseSeconds = try c.decodeIfPresent(Double.self, forKey: .autoEraseSeconds) ?? autoEraseSeconds
    }
}

public struct ScreenToolsSettings: Codable, Equatable, Sendable {
    public var spotlight = SpotlightSettings()
    public var zoom = ZoomSettings()
    public var highlight = HighlightSettings()
    public var draw = DrawSettings()
    public var hotkeys = HotkeyConfig.default
    /// Barre d'outils flottante affichée quand un outil est actif.
    public var toolbarVisible = true
    public init() {}

    private enum CodingKeys: String, CodingKey { case spotlight, zoom, highlight, draw, hotkeys, toolbarVisible }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        spotlight = try c.decodeIfPresent(SpotlightSettings.self, forKey: .spotlight) ?? spotlight
        zoom = try c.decodeIfPresent(ZoomSettings.self, forKey: .zoom) ?? zoom
        highlight = try c.decodeIfPresent(HighlightSettings.self, forKey: .highlight) ?? highlight
        draw = try c.decodeIfPresent(DrawSettings.self, forKey: .draw) ?? draw
        hotkeys = try c.decodeIfPresent(HotkeyConfig.self, forKey: .hotkeys) ?? hotkeys
        toolbarVisible = try c.decodeIfPresent(Bool.self, forKey: .toolbarVisible) ?? toolbarVisible
    }

    /// Ramène chaque valeur dans une plage utilisable.
    public func clamped() -> ScreenToolsSettings {
        var s = self
        func unit(_ v: Double) -> Double { min(max(v, 0), 1) }
        func color(_ c: RGBA) -> RGBA { RGBA(unit(c.r), unit(c.g), unit(c.b), unit(c.a)) }
        s.spotlight.radius = min(max(s.spotlight.radius, 30), 600)
        s.spotlight.opacity = min(max(s.spotlight.opacity, 0.05), 0.95)
        s.spotlight.feather = min(max(s.spotlight.feather, 0), s.spotlight.radius)
        s.spotlight.color = color(s.spotlight.color).withAlpha(1)
        s.zoom.factor = ZoomGeometry.clampFactor(s.zoom.factor)
        s.zoom.lensSize = min(max(s.zoom.lensSize, 120), 800)
        s.zoom.borderWidth = min(max(s.zoom.borderWidth, 0), 12)
        s.zoom.wheelStep = min(max(s.zoom.wheelStep, 0.05), 1)
        s.zoom.framesPerSecond = min(max(s.zoom.framesPerSecond, 15), 60)
        s.zoom.borderColor = color(s.zoom.borderColor)
        s.highlight.size = min(max(s.highlight.size, 20), 300)
        s.highlight.opacity = min(max(s.highlight.opacity, 0.05), 0.9)
        s.highlight.color = color(s.highlight.color).withAlpha(1)
        s.draw.lineWidth = min(max(s.draw.lineWidth, 1), 50)
        s.draw.opacity = min(max(s.draw.opacity, 0.1), 1)
        s.draw.fontSize = min(max(s.draw.fontSize, 12), 160)
        s.draw.autoEraseSeconds = min(max(s.draw.autoEraseSeconds, 0), 60)
        s.draw.color = color(s.draw.color)
        s.draw.whiteboardColor = color(s.draw.whiteboardColor).withAlpha(1)
        var fav = s.draw.favorites.prefix(5).map(color)
        while fav.count < 5 { fav.append(RGBA.defaultFavorites[fav.count]) }
        s.draw.favorites = fav
        return s
    }
}
