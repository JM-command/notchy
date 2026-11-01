//
//  AudioSources.swift
//  Notchy
//
//  Choix de la source audio et des périphériques (caméra, micro). Logique pure.
//

import Foundation

public enum AudioSourceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, microphone, system, both

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Aucun son"
        case .microphone: return "Micro"
        case .system: return "Son de l'ordinateur"
        case .both: return "Micro + ordinateur"
        }
    }
    public var usesMicrophone: Bool { self == .microphone || self == .both }
    public var usesSystemAudio: Bool { self == .system || self == .both }

    /// Mode après refus de l'autorisation micro : on garde ce qui reste possible.
    public var withoutMicrophone: AudioSourceMode {
        switch self {
        case .microphone: return .none
        case .both: return .system
        default: return self
        }
    }
}

public struct DeviceInfo: Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct DeviceResolution: Equatable, Sendable {
    /// Identifiant à utiliser, nil pour le périphérique par défaut du système.
    public var id: String?
    /// Vrai si le périphérique choisi a disparu et qu'on retombe sur le défaut.
    public var fellBack: Bool
}

public enum DeviceSelection {
    public static func resolve(selectedID: String?, available: [String]) -> DeviceResolution {
        guard let selectedID else { return DeviceResolution(id: nil, fellBack: false) }
        if available.contains(selectedID) { return DeviceResolution(id: selectedID, fellBack: false) }
        return DeviceResolution(id: nil, fellBack: true)
    }

    /// Valeurs du menu : "none", "default" ou l'identifiant du périphérique.
    public static let noneTag = "none"
    public static let defaultTag = "default"

    public static func tag(enabled: Bool, id: String?) -> String {
        enabled ? (id ?? defaultTag) : noneTag
    }

    public static func decode(tag: String) -> (enabled: Bool, id: String?) {
        switch tag {
        case noneTag: return (false, nil)
        case defaultTag: return (true, nil)
        default: return (true, tag)
        }
    }

    public static func title(forTag tag: String, in devices: [DeviceInfo], none: String, fallback: String) -> String {
        switch tag {
        case noneTag: return none
        case defaultTag: return fallback
        default: return devices.first(where: { $0.id == tag })?.name ?? "\(fallback) (introuvable)"
        }
    }
}

/// Mixage de plusieurs sources audio PCM Float32 entrelacées en une seule piste. Chaque source
/// pose ses échantillons à une position absolue (en images audio) ; le mixeur additionne puis rend
/// des blocs contigus. Une source muette ne bloque pas la sortie plus de `maxLag` images.
public struct AudioMixer: Sendable {
    public let channels: Int
    public let maxLag: Int
    private var accumulator: [Float] = []
    private var flushed: Int = 0
    private var ends: [Int: Int] = [:]
    private let sources: Set<Int>

    public init(sources: Set<Int>, channels: Int = 2, maxLag: Int = 9_600) {
        self.sources = sources
        self.channels = channels
        self.maxLag = maxLag
    }

    /// Position (en images) du premier échantillon pas encore rendu.
    public var flushedFrame: Int { flushed }

    public mutating func add(source: Int, startFrame: Int, samples: [Float]) {
        guard sources.contains(source), !samples.isEmpty else { return }
        var start = startFrame
        var data = samples[...]
        if start < flushed {
            let skip = (flushed - start) * channels
            guard skip < data.count else { return }
            data = data.dropFirst(skip)
            start = flushed
        }
        let frames = data.count / channels
        let offset = (start - flushed) * channels
        let needed = offset + frames * channels
        if accumulator.count < needed { accumulator.append(contentsOf: repeatElement(0, count: needed - accumulator.count)) }
        var i = offset
        for value in data.prefix(frames * channels) {
            accumulator[i] += value
            i += 1
        }
        ends[source] = max(ends[source] ?? 0, start + frames)
    }

    /// Rend le bloc prêt (position de départ et échantillons), ou nil. `force` vide tout.
    public mutating func drain(force: Bool = false) -> (startFrame: Int, samples: [Float])? {
        guard let maxEnd = ends.values.max() else { return nil }
        let target: Int
        if force {
            target = maxEnd
        } else {
            let minEnd = sources.map { ends[$0] ?? flushed }.min() ?? flushed
            target = max(minEnd, maxEnd - maxLag)
        }
        let frames = target - flushed
        guard frames > 0 else { return nil }
        let count = min(frames * channels, accumulator.count)
        var block = Array(accumulator.prefix(count))
        for i in block.indices { block[i] = max(-1, min(1, block[i])) }
        accumulator.removeFirst(count)
        let start = flushed
        flushed += count / channels
        return (start, block)
    }
}
