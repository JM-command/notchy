//
//  QuotaChartData.swift
//  Notchy
//
//  Logique pure (Foundation seulement, testée par Scripts/test-quota-pace.sh) :
//  courbe en marches, filtre de cohérence du cycle, import de l'historique d'Agent Burn,
//  textes de l'écart au rythme et du temps avant reset.
//

import Foundation

extension QuotaChartMath {
    /// Courbe « maintenue jusqu'au relevé suivant, puis marche » : chaque relevé ajoute le point
    /// (date, valeur précédente) puis (date, nouvelle valeur). Se prolonge jusqu'à `until`.
    static func stepPoints(_ samples: [QuotaSample], until: Date?) -> [QuotaSample] {
        let sorted = samples.enumerated().sorted {
            $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date < $1.element.date
        }.map(\.element)
        var result: [QuotaSample] = []
        for sample in sorted {
            if let last = result.last, last.remaining != sample.remaining, last.date < sample.date {
                result.append(QuotaSample(date: sample.date, remaining: last.remaining))
            }
            result.append(sample)
        }
        if let until, let last = result.last, until > last.date {
            result.append(QuotaSample(date: until, remaining: last.remaining))
        }
        return result
    }
}

extension QuotaJournalData {
    /// Le restant ne remonte jamais dans un même cycle : un relevé plus bas que le plus haut
    /// des relevés suivants (de plus d'un point) est un sur-comptage du fournisseur, on l'écarte.
    static func consistent(_ samples: [QuotaSample]) -> [QuotaSample] {
        var maxLater = -Double.infinity
        var kept: [QuotaSample] = []
        for sample in samples.reversed() {
            if sample.remaining < maxLater - 1 { continue }
            maxLater = max(maxLater, sample.remaining)
            kept.append(sample)
        }
        return kept.reversed()
    }

    /// Fusionne des relevés importés avec la série existante (tri par date, mêmes règles de purge).
    mutating func merge(_ imported: [QuotaSample], key: String) {
        guard !imported.isEmpty else { return }
        let all = ((series[key] ?? []) + imported).enumerated().sorted {
            $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date < $1.element.date
        }.map(\.element)
        series[key] = nil
        for sample in all { record(sample, key: key) }
    }
}

/// Import optionnel de l'historique de quotas qu'Agent Burn (app installée) enregistre dans
/// `~/Library/Application Support/Agent Burn/quota-readings.csv`. On ne lit que des dates
/// et des pourcentages, jamais de jeton ni de colonne d'identification.
enum AgentBurnHistory {
    /// Clé de série du journal pour (agent du CSV, durée de fenêtre en minutes), nil si ignoré.
    static func key(agent: String, windowMinutes: Double) -> String? {
        switch (agent, Int(windowMinutes.rounded())) {
        case ("claude", 10_080): return "claude.weekly"
        case ("claude-session", 300): return "claude.5h"
        case ("codex", 10_080): return "codex.weekly"
        default: return nil
        }
    }

    /// Lit les lignes du CSV. Les colonnes sont comptées depuis la fin car la source peut contenir des virgules.
    static func parse(_ text: String, since: Date) -> [String: [QuotaSample]] {
        var result: [String: [QuotaSample]] = [:]
        for line in text.split(whereSeparator: \.isNewline).dropFirst() {
            let f = line.split(separator: ",", omittingEmptySubsequences: false)
            guard f.count >= 10, let ms = Double(f[1]),
                  let minutes = Double(f[f.count - 6]), let used = Double(f[f.count - 5]),
                  used.isFinite, (0...100).contains(used),
                  let key = key(agent: String(f[f.count - 7]), windowMinutes: minutes)
            else { continue }
            let date = Date(timeIntervalSince1970: ms / 1000)
            guard date >= since else { continue }
            result[key, default: []].append(QuotaSample(date: date, remaining: 100 - used))
        }
        return result
    }

    static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Agent Burn", isDirectory: true)
            .appendingPathComponent("quota-readings.csv")
    }
}

enum QuotaText {
    /// « +5 pts d'avance » ou « −0,3 pts de retard » ; rouge dès −0,05 comme Agent Burn.
    static func paceBadge(delta: Double) -> (text: String, ahead: Bool) {
        let magnitude = number(abs(delta))
        if abs(delta) < 0.05 { return ("rythme tenu", true) }
        return delta > 0 ? ("+\(magnitude) pts d'avance", true) : ("−\(magnitude) pts de retard", false)
    }

    static func number(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded()
            ? String(Int(rounded)) : String(format: "%.1f", rounded).replacingOccurrences(of: ".", with: ",")
    }

    /// Durée avant reset : « 3 h 26 », « 1 j 4 h », « 42 min ».
    static func resetIn(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(seconds / 60))
        if minutes >= 1440 {
            let days = minutes / 1440, hours = (minutes % 1440) / 60
            return hours == 0 ? "\(days) j" : "\(days) j \(hours) h"
        }
        if minutes >= 60 { return "\(minutes / 60) h \(String(format: "%02d", minutes % 60))" }
        return "\(minutes) min"
    }
}
