import Foundation

public enum ScreenToolAction: String, Codable, CaseIterable, Sendable {
    case toggleSpotlight, toggleZoom, toggleDraw, toggleHighlight, deactivate
}

/// Raccourci global au format Carbon (code de touche virtuel + masque de modificateurs Carbon).
public struct Shortcut: Codable, Hashable, Sendable {
    public static let cmd: UInt32 = 256        // cmdKey
    public static let shift: UInt32 = 512      // shiftKey
    public static let option: UInt32 = 2048    // optionKey
    public static let control: UInt32 = 4096   // controlKey

    public var keyCode: UInt32
    public var modifiers: UInt32
    public init(keyCode: UInt32, modifiers: UInt32) { self.keyCode = keyCode; self.modifiers = modifiers }

    /// Un raccourci global doit avoir au moins Cmd, Option ou Contrôle (Maj seul gênerait la frappe normale).
    public var isValid: Bool { modifiers & (Self.cmd | Self.option | Self.control) != 0 }

    static let ansiNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q",
        13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5",
        25: "9", 26: "7", 28: "8", 29: "0", 31: "O", 32: "U", 34: "I", 35: "P", 37: "L", 38: "J", 40: "K",
        45: "N", 46: "M", 49: "Espace", 53: "Échap",
    ]

    public var displayString: String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.cmd != 0 { s += "⌘" }
        return s + (Self.ansiNames[keyCode] ?? "#\(keyCode)")
    }
}

public struct HotkeyConfig: Codable, Equatable, Sendable {
    public var bindings: [ScreenToolAction: Shortcut]
    public init(bindings: [ScreenToolAction: Shortcut]) { self.bindings = bindings }

    /// Ctrl+Option + S (spotlight), Z (zoom), D (dessin), H (curseur), X (tout désactiver).
    public static let `default` = HotkeyConfig(bindings: [
        .toggleSpotlight: Shortcut(keyCode: 1, modifiers: Shortcut.control | Shortcut.option),
        .toggleZoom: Shortcut(keyCode: 6, modifiers: Shortcut.control | Shortcut.option),
        .toggleDraw: Shortcut(keyCode: 2, modifiers: Shortcut.control | Shortcut.option),
        .toggleHighlight: Shortcut(keyCode: 4, modifiers: Shortcut.control | Shortcut.option),
        .deactivate: Shortcut(keyCode: 7, modifiers: Shortcut.control | Shortcut.option),
    ])

    /// Paires d'actions qui partagent le même raccourci.
    public func conflicts() -> [(ScreenToolAction, ScreenToolAction)] {
        let items = bindings.sorted { $0.key.rawValue < $1.key.rawValue }
        var out: [(ScreenToolAction, ScreenToolAction)] = []
        for i in 0..<items.count {
            for j in (i + 1)..<items.count where items[i].value == items[j].value {
                out.append((items[i].key, items[j].key))
            }
        }
        return out
    }

    public func invalidActions() -> [ScreenToolAction] {
        bindings.filter { !$0.value.isValid }.map(\.key).sorted { $0.rawValue < $1.rawValue }
    }
}
