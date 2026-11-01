import Foundation

public enum OCRText {
    /// Lignes reconnues -> texte : espaces de fin retirés, lignes vides ignorées.
    public static func join(_ lines: [String]) -> String {
        lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Aperçu d'une ligne pour la notch.
    public static func preview(_ text: String, limit: Int = 140) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return flat.count > limit ? String(flat.prefix(limit)) + "…" : flat
    }
}
