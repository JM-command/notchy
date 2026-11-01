//
//  QuotaJournal.swift
//  Notchy
//
//  Persistance du journal des relevés dans ~/Library/Application Support/Notchy/.
//  Seulement des dates et des pourcentages : aucun jeton, aucun identifiant.
//

import Foundation

enum QuotaJournal {
    static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Notchy", isDirectory: true)
            .appendingPathComponent("quota-history.json")
    }

    static func load() -> QuotaJournalData {
        #if DEBUG
        if DemoMode.isOn { return QuotaJournalData() }
        #endif
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let journal = try? decoder.decode(QuotaJournalData.self, from: data)
        else { return QuotaJournalData() }
        return journal
    }

    static func save(_ journal: QuotaJournalData) {
        #if DEBUG
        if DemoMode.isOn { return }
        #endif
        guard let url = fileURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .secondsSince1970
            try encoder.encode(journal).write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // L'historique est un confort : un échec d'écriture ne doit rien casser.
        }
    }
}
