import Foundation

public enum CaptureNaming {
    /// `Notchy 2026-11-01 à 14.32.05.png` : pas de « : » (interdit dans un nom de fichier du Finder).
    public static func fileName(
        date: Date, format: CaptureFormat,
        calendar: Calendar = .current, prefix: String = "Notchy"
    ) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(format: "%04d-%02d-%02d à %02d.%02d.%02d",
                           c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        return "\(prefix) \(stamp).\(format.fileExtension)"
    }

    /// Premier nom libre : `nom.ext`, puis `nom 2.ext`, `nom 3.ext`... (insensible à la casse).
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
}
