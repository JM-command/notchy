//
//  RecorderOutput.swift
//  Notchy
//
//  Dossier de sortie (~/Movies/Notchy par défaut) et nommage des fichiers.
//

import Foundation

public enum RecorderOutput {
    public static func folder(custom: String?, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if let custom, !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        return home.appendingPathComponent("Movies", isDirectory: true).appendingPathComponent("Notchy", isDirectory: true)
    }

    /// "Notchy 2026-11-01 à 14.30.05.mp4" (pas de deux-points : interdits dans les noms Finder).
    public static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "Notchy %04d-%02d-%02d à %02d.%02d.%02d.mp4",
                      c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// Ajoute " 2", " 3"... si le fichier existe déjà.
    public static func uniqueURL(in folder: URL, name: String, exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var index = 2
        while exists(candidate) {
            candidate = folder.appendingPathComponent("\(base) \(index).\(ext)")
            index += 1
        }
        return candidate
    }

    public static func nextURL(settings: RecorderSettings, date: Date = Date(), calendar: Calendar = .current,
                               home: URL = FileManager.default.homeDirectoryForCurrentUser,
                               exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        uniqueURL(in: settings.outputFolder(home: home), name: fileName(for: date, calendar: calendar), exists: exists)
    }
}
