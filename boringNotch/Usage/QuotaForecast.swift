//
//  QuotaForecast.swift
//  Notchy
//
//  Calculs purs de l'onglet Usage : prévision, rythme régulier, verdict et historique borné.
//  Aucune dépendance UI, testé par Scripts/test-quota-pace.sh.
//  Principes repris de Usage.swift et QuotaHistory.swift d'Agent Burn (MIT), voir THIRD_PARTY_LICENSES.
//

import Foundation

/// Un relevé : date et pourcentage restant (100 = plein).
struct QuotaSample: Codable, Equatable, Sendable {
    let date: Date
    let remaining: Double
}

/// Prévision d'une fenêtre à l'instant `now`. Tout est dérivé du relevé et de l'heure de reset.
struct QuotaForecast: Equatable, Sendable {
    let remaining: Double
    let start: Date
    let reset: Date
    let observedAt: Date
    /// Part de la fenêtre écoulée, entre 0 et 1.
    let elapsed: Double
    /// Usage projeté en fin de fenêtre (en %), nil sans usage ou sans temps écoulé.
    let projectedUse: Double?

    /// Sous cette part de fenêtre écoulée, l'extrapolation n'a pas de sens (quelques minutes d'un cycle neuf).
    static let minElapsedForForecast = 0.03

    init(_ snapshot: QuotaSnapshot, at now: Date) {
        let duration = max(snapshot.windowMinutes * 60, 1)
        let used = min(max(snapshot.usedPercent, 0), 100)
        remaining = 100 - used
        reset = snapshot.resetAt
        start = snapshot.resetAt.addingTimeInterval(-duration)
        observedAt = now
        elapsed = min(max(now.timeIntervalSince(start) / duration, 0), 1)
        projectedUse = (elapsed >= Self.minElapsedForForecast && used > 0) ? used / elapsed : nil
    }

    var duration: TimeInterval { reset.timeIntervalSince(start) }

    /// Date où le quota serait vide au rythme actuel, seulement si c'est avant le reset.
    var runOutDate: Date? {
        guard let projectedUse, projectedUse > 100, remaining > 0 else { return nil }
        let date = start.addingTimeInterval(duration * 100 / projectedUse)
        return date < reset ? date : nil
    }

    /// Fraction restante en fin de fenêtre au rythme actuel (0 si vide avant).
    var projectedRemaining: Double? {
        projectedUse.map { max(0, 100 - $0) }
    }

    /// Jours d'avance du vide sur le reset (0 si tient jusqu'au reset).
    var daysEarly: Double {
        guard let runOutDate else { return 0 }
        return reset.timeIntervalSince(runOutDate) / 86_400
    }

    /// Restant théorique à `date` si on consommait régulièrement du début à la fin.
    func idealRemaining(at date: Date) -> Double {
        max(0, min(100, 100 * (1 - date.timeIntervalSince(start) / duration)))
    }

    /// Écart toléré (points) sous le rythme régulier avant de passer en rouge.
    static let behindTolerance = 2.0

    /// En retard seulement si le restant est nettement sous le rythme, et pas en tout début de cycle.
    func isBehind(delta: Double, at date: Date) -> Bool {
        let elapsedAtDate = date.timeIntervalSince(start) / duration
        guard elapsedAtDate >= Self.minElapsedForForecast else { return false }
        return delta < -Self.behindTolerance
    }

    var isBehind: Bool { isBehind(delta: paceDelta, at: observedAt) }

    /// Écart au rythme régulier en points : positif = en avance (il reste plus que prévu).
    var paceDelta: Double { remaining - idealRemaining(at: observedAt) }

    /// Budget conseillé en % par jour pour tenir jusqu'au reset.
    var dailyAllowance: Double? {
        let left = reset.timeIntervalSince(observedAt)
        guard left > 0 else { return nil }
        return remaining / (left / 86_400)
    }

    /// Budget conseillé en % par heure.
    var hourlyAllowance: Double? { dailyAllowance.map { $0 / 24 } }

    /// Point d'arrivée de la prévision : (date, restant) au vide ou au reset.
    var forecastEnd: (date: Date, remaining: Double)? {
        guard projectedUse != nil else { return nil }
        if let runOutDate { return (runOutDate, 0) }
        return (reset, projectedRemaining ?? remaining)
    }
}

enum QuotaVerdict: Equatable {
    case empty
    /// Rien à prévoir : pas d'usage ou fenêtre à peine commencée.
    case noForecast
    case roomToSpare
    /// Le vide arrive avant le reset.
    case atRisk(runOutDate: Date)

    static func of(_ forecast: QuotaForecast) -> QuotaVerdict {
        if forecast.remaining <= 0 { return .empty }
        if let date = forecast.runOutDate { return .atRisk(runOutDate: date) }
        if forecast.projectedUse == nil { return .noForecast }
        return .roomToSpare
    }
}

/// Segments pour colorer la courbe : vert quand elle est au-dessus du rythme régulier, rouge sinon.
struct QuotaSegment: Equatable {
    let from: QuotaSample
    let to: QuotaSample
    let ahead: Bool
}

enum QuotaChartMath {
    /// Découpe la courbe enregistrée en segments, coupés aux croisements du rythme régulier.
    /// Un segment n'est « en retard » (rouge) que si son écart moyen est nettement sous le rythme.
    static func segments(_ samples: [QuotaSample], forecast: QuotaForecast) -> [QuotaSegment] {
        let sorted = samples.sorted { $0.date < $1.date }
        func delta(_ x: QuotaSample) -> Double { x.remaining - forecast.idealRemaining(at: x.date) }
        func segment(_ a: QuotaSample, _ b: QuotaSample) -> QuotaSegment {
            let mid = a.date.addingTimeInterval(b.date.timeIntervalSince(a.date) / 2)
            return QuotaSegment(
                from: a, to: b, ahead: !forecast.isBehind(delta: (delta(a) + delta(b)) / 2, at: mid))
        }
        var result: [QuotaSegment] = []
        for (a, b) in zip(sorted, sorted.dropFirst()) {
            let da = delta(a), db = delta(b)
            if da * db < 0 {
                let t = da / (da - db)
                let cross = QuotaSample(
                    date: a.date.addingTimeInterval(b.date.timeIntervalSince(a.date) * t),
                    remaining: a.remaining + (b.remaining - a.remaining) * t)
                result.append(segment(a, cross))
                result.append(segment(cross, b))
            } else {
                result.append(segment(a, b))
            }
        }
        return result
    }
}

/// Journal borné des relevés, une série par fenêtre (ex. "claude.weekly").
struct QuotaJournalData: Codable, Equatable, Sendable {
    var series: [String: [QuotaSample]] = [:]

    static let maxSamplesPerSeries = 3000
    static let maxAge: TimeInterval = 35 * 86_400
    /// Deux relevés plus proches que cela ne portent pas d'information : on remplace.
    static let minSpacing: TimeInterval = 120

    /// Ajoute un relevé. Ignore les valeurs invalides, limite l'âge et la taille.
    mutating func record(_ sample: QuotaSample, key: String) {
        guard sample.remaining.isFinite, (0...100).contains(sample.remaining) else { return }
        var list = series[key] ?? []
        if let last = list.last {
            if sample.date < last.date { return }
            let tooClose = sample.date.timeIntervalSince(last.date) < Self.minSpacing
                && abs(sample.remaining - last.remaining) < 0.5
            // Plateau : on garde le début et on avance seulement le dernier point.
            let plateau = list.count >= 2 && abs(sample.remaining - last.remaining) < 0.01
                && abs(list[list.count - 2].remaining - last.remaining) < 0.01
            if tooClose || plateau {
                list[list.count - 1] = sample
                series[key] = list
                return
            }
        }
        list.append(sample)
        list.removeAll { sample.date.timeIntervalSince($0.date) > Self.maxAge }
        if list.count > Self.maxSamplesPerSeries { list.removeFirst(list.count - Self.maxSamplesPerSeries) }
        series[key] = list
    }

    /// Relevés du cycle courant : entre le début de la fenêtre et son reset.
    func cycleSamples(key: String, forecast: QuotaForecast) -> [QuotaSample] {
        Self.consistent((series[key] ?? []).filter {
            $0.date >= forecast.start.addingTimeInterval(-300) && $0.date <= forecast.reset.addingTimeInterval(300)
        })
    }
}

/// Niveau d'alerte de l'anneau de la barre fermée, d'après le quota RESTANT (0 à 1).
enum QuotaLevel: Equatable {
    case good, warning, critical

    static func of(remaining: Double) -> QuotaLevel {
        if remaining > 0.4 { return .good }
        if remaining > 0.15 { return .warning }
        return .critical
    }
}

enum QuotaWorst {
    /// Initiale affichée dans l'anneau : C pour Claude, X pour Codex.
    static func initial(_ agent: String) -> String {
        switch agent {
        case "claude": return "C"
        case "codex": return "X"
        default: return String(agent.prefix(1)).uppercased()
        }
    }

    /// Agent au restant le plus bas ; en cas d'égalité, le premier de la liste.
    static func pick(_ items: [(agent: String, remaining: Double)]) -> (agent: String, remaining: Double)? {
        var best: (agent: String, remaining: Double)?
        for item in items where item.remaining.isFinite {
            if best == nil || item.remaining < best!.remaining { best = item }
        }
        return best
    }
}
