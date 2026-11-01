//
//  DemoMode.swift
//  Notchy
//
//  Mode démo (build Debug uniquement, NOTCHY_DEMO=1) pour les captures du site.
//  Données fictives seulement : aucune lecture de ~/.claude, ~/.codex, du journal réel ni du CLI.
//

#if DEBUG
import Foundation

enum DemoMode {
    static let isOn = ProcessInfo.processInfo.environment["NOTCHY_DEMO"] == "1"

    /// Dossier temporaire du mode démo (dépôt, etc.), jamais le vrai dossier de l'app.
    static var scratchRoot: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("NotchyDemo", isDirectory: true)
    }

    private static func report(_ agent: String, plan: String, used: Double, elapsed: Double, windowMinutes: Double) -> HarnessReport {
        let window = QuotaWindow(windowMinutes: windowMinutes, usedPercent: used, elapsedPercent: elapsed, apiEquivalentSpent: 0)
        return HarnessReport(
            agent: agent, plan: plan, liveLimits: true, window: window, apiEquivalentPerMonth: 0,
            pricePerMonth: nil, resetCreditsAvailable: nil, topModels: nil)
    }

    /// États de quota et journal fictifs, cohérents entre eux (courbes qui descendent jusqu'au relevé actuel).
    static func usage(now: Date = Date()) -> (states: [String: QuotaState], journal: QuotaJournalData, cost: Double) {
        let week: Double = 7 * 24 * 60
        let claudeWeekly = QuotaSnapshot(label: "Hebdo", usedPercent: 38, windowMinutes: week, resetAt: now.addingTimeInterval(2.6 * 86_400))
        let claudeSession = QuotaSnapshot(label: "5 h", usedPercent: 27, windowMinutes: 300, resetAt: now.addingTimeInterval(2.4 * 3_600))
        let codexWeekly = QuotaSnapshot(label: "Hebdo", usedPercent: 22, windowMinutes: week, resetAt: now.addingTimeInterval(4.1 * 86_400))
        func quota(_ agent: String, plan: String, _ windows: [QuotaSnapshot]) -> QuotaState {
            let main = windows.last!
            return .loaded(AgentQuota(
                report: report(agent, plan: plan, used: main.usedPercent, elapsed: main.elapsedPercent(at: now), windowMinutes: main.windowMinutes),
                windows: windows, readAt: now, isStale: false))
        }
        let states: [String: QuotaState] = [
            "claude": quota("claude", plan: "Max", [claudeSession, claudeWeekly]),
            "codex": quota("codex", plan: "Plus", [codexWeekly]),
        ]

        var journal = QuotaJournalData()
        func fill(_ key: String, _ snapshot: QuotaSnapshot, step: TimeInterval, wobble: Double) {
            let start = snapshot.resetAt.addingTimeInterval(-snapshot.windowMinutes * 60)
            let span = now.timeIntervalSince(start)
            var t: TimeInterval = 0
            while t < span {
                let progress = t / span
                // Consommation par à-coups : la courbe monte plus vite en journée.
                let eased = progress + 0.06 * sin(progress * 14) * wobble
                let used = min(max(snapshot.usedPercent * eased, 0), snapshot.usedPercent)
                journal.record(QuotaSample(date: start.addingTimeInterval(t), remaining: 100 - used), key: key)
                t += step
            }
            journal.record(QuotaSample(date: now, remaining: 100 - snapshot.usedPercent), key: key)
        }
        fill("claude.weekly", claudeWeekly, step: 3 * 3_600, wobble: 1)
        fill("claude.5h", claudeSession, step: 10 * 60, wobble: 0.6)
        fill("codex.weekly", codexWeekly, step: 3 * 3_600, wobble: 0.8)
        return (states, journal, 4.18)
    }
}
#endif
