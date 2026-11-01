import Foundation

public enum DepotNaming {
    /// Nettoie un nom de fichier : pas de séparateur de chemin, pas de nom vide ni caché, longueur bornée.
    public static func sanitize(_ name: String, fallback: String = "Sans nom") -> String {
        var cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        if cleaned.isEmpty { return fallback }
        if cleaned.count > 120 {
            let ext = (cleaned as NSString).pathExtension
            let base = String((cleaned as NSString).deletingPathExtension.prefix(100))
            cleaned = ext.isEmpty || ext.count > 10 ? base : base + "." + ext
        }
        return cleaned
    }

    /// Premier nom libre : `nom.ext`, puis `nom 2.ext`, `nom 3.ext`... (comparaison insensible à la casse).
    public static func unique(_ name: String, existing: Set<String>) -> String {
        let taken = Set(existing.map { $0.lowercased() })
        guard taken.contains(name.lowercased()) else { return name }
        let ext = (name as NSString).pathExtension
        let base = (name as NSString).deletingPathExtension
        var n = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            if !taken.contains(candidate.lowercased()) { return candidate }
            n += 1
        }
    }

    /// Nom d'un texte déposé : les premiers mots, en `.txt`.
    public static func textFileName(for text: String) -> String {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let words = firstLine.split(separator: " ").prefix(6).joined(separator: " ")
        let base = sanitize(String(words.prefix(40)), fallback: "Texte")
        return base + ".txt"
    }
}
