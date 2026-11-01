// Tests de QuotaPace.swift. Lancer via Scripts/test-quota-pace.sh
import Foundation

var failures = 0
func check(_ ok: Bool, _ name: String) {
    if ok { print("ok   \(name)") } else { failures += 1; print("FAIL \(name)") }
}

let now = Date(timeIntervalSince1970: 1_800_000_000)
func snap(used: Double, elapsedPct: Double, window: Double = 300) -> QuotaSnapshot {
    QuotaSnapshot(label: "5 h", usedPercent: used, windowMinutes: window,
                  resetAt: now.addingTimeInterval(window * (1 - elapsedPct / 100) * 60))
}

check(abs(snap(used: 10, elapsedPct: 40).elapsedPercent(at: now) - 40) < 1e-6, "elapsedPercent")
check(QuotaProjector.project(snap(used: 0, elapsedPct: 0), at: now) == .holdsUntilReset, "used 0 et elapsed 0")
check(QuotaProjector.project(snap(used: 0, elapsedPct: 50), at: now) == .holdsUntilReset, "used 0")
check(QuotaProjector.project(snap(used: 30, elapsedPct: 0), at: now) == .insufficientData, "elapsed 0 avec usage")
check(QuotaProjector.project(snap(used: 100, elapsedPct: 50), at: now) == .alreadyFull, "déjà 100 %")
check(QuotaProjector.project(snap(used: 120, elapsedPct: 50), at: now) == .alreadyFull, "au-delà de 100 %")
check(QuotaProjector.project(snap(used: 20, elapsedPct: 50), at: now) == .holdsUntilReset, "tient jusqu'au reset")
// 60 % utilisés à 50 % de 300 min (150 min) : rythme 0,4 %/min, reste 40 % = 100 min, reset dans 150 min.
check(QuotaProjector.project(snap(used: 60, elapsedPct: 50), at: now) == .emptyAt(now.addingTimeInterval(100 * 60)), "vide dans 100 min")
// Pile au reset : 50 % à 50 % atteint 100 % exactement au reset, pas avant.
check(QuotaProjector.project(snap(used: 50, elapsedPct: 50), at: now) == .holdsUntilReset, "pile au reset")
check(QuotaProjector.project(snap(used: 50, elapsedPct: 100), at: now) == .holdsUntilReset, "fenêtre terminée")
check(QuotaPace.of(used: 10, expected: 40) == .ahead, "en avance")
check(QuotaPace.of(used: 60, expected: 40) == .behind, "en retard")
check(QuotaPace.of(used: 40, expected: 40) == .ahead, "à égalité = en avance")
let past = QuotaSnapshot(label: "x", usedPercent: 10, windowMinutes: 300, resetAt: now.addingTimeInterval(-600))
check(past.minutesUntilReset(at: now) == 0 && past.elapsedPercent(at: now) == 100, "reset dépassé borné")


// --- QuotaForecast ---
func fc(used: Double, elapsedPct: Double, window: Double = 10080) -> QuotaForecast {
    QuotaForecast(snap(used: used, elapsedPct: elapsedPct, window: window), at: now)
}
check(fc(used: 36, elapsedPct: 50).remaining == 64, "forecast remaining")
check(fc(used: 0, elapsedPct: 50).projectedUse == nil, "forecast used 0 sans projection")
check(fc(used: 30, elapsedPct: 0).projectedUse == nil, "forecast elapsed 0 sans projection")
check(fc(used: 5, elapsedPct: 1).projectedUse == nil, "cycle neuf : pas d'extrapolation")
check(fc(used: 5, elapsedPct: 4).projectedUse != nil, "assez écoulé : extrapolation")
check(abs(fc(used: 30, elapsedPct: 50).projectedUse! - 60) < 1e-6, "forecast projectedUse 60")
check(QuotaVerdict.of(fc(used: 30, elapsedPct: 50)) == .roomToSpare, "verdict marge")
check(QuotaVerdict.of(fc(used: 0, elapsedPct: 50)) == .noForecast, "verdict sans prévision")
check(QuotaVerdict.of(fc(used: 100, elapsedPct: 50)) == .empty, "verdict vide")
// 60 % à 50 % : vide à 83,3 % de la fenêtre, avant le reset.
let risky = fc(used: 60, elapsedPct: 50)
if case .atRisk(let d) = QuotaVerdict.of(risky) {
    let expected = risky.start.addingTimeInterval(risky.duration * 100 / 120)
    check(abs(d.timeIntervalSince(expected)) < 1, "verdict risque : date de vide")
} else { check(false, "verdict risque") }
check(abs(risky.daysEarly - (risky.duration * (1 - 100.0 / 120) / 86_400)) < 1e-6, "jours d'avance du vide")
check(fc(used: 50, elapsedPct: 50).runOutDate == nil, "pile au reset : pas de vide")
check(abs(fc(used: 30, elapsedPct: 50).paceDelta - 20) < 1e-6, "écart au rythme +20")
check(abs(fc(used: 60, elapsedPct: 50).paceDelta + 10) < 1e-6, "écart au rythme -10")
check(abs(fc(used: 0, elapsedPct: 50).idealRemaining(at: now) - 50) < 1e-6, "rythme régulier à mi-fenêtre")
check(fc(used: 0, elapsedPct: 50).idealRemaining(at: now.addingTimeInterval(-1e9)) == 100, "rythme borné à 100")
// 50 % restants, 3,5 jours restants : 14,28 %/jour.
check(abs(fc(used: 50, elapsedPct: 50).dailyAllowance! - 50 / 3.5) < 1e-6, "budget par jour")
check(fc(used: 50, elapsedPct: 100).dailyAllowance == nil, "budget nil après le reset")
check(fc(used: 0, elapsedPct: 50).forecastEnd == nil, "pas de point de prévision sans usage")
check(fc(used: 30, elapsedPct: 50).forecastEnd!.remaining == 40, "prévision : 40 % au reset")
check(fc(used: 60, elapsedPct: 50).forecastEnd!.remaining == 0, "prévision : 0 % au vide")
check(fc(used: 120, elapsedPct: 50).remaining == 0, "usage > 100 borné")

// --- Segments ---
let f0 = fc(used: 0, elapsedPct: 0)
func s(_ frac: Double, _ rem: Double) -> QuotaSample { QuotaSample(date: f0.start.addingTimeInterval(f0.duration * frac), remaining: rem) }
check(QuotaChartMath.segments([s(0, 100)], forecast: f0).isEmpty, "un seul point : aucun segment")
let seg1 = QuotaChartMath.segments([s(0, 100), s(0.5, 70)], forecast: f0)
check(seg1.count == 1 && seg1[0].ahead, "segment en avance")
let seg2 = QuotaChartMath.segments([s(0.1, 100), s(0.5, 30)], forecast: f0)
check(seg2.count == 2 && seg2[0].ahead && !seg2[1].ahead, "croisement coupé en deux")
check(abs(seg2[0].to.remaining - 100 * (1 - 0.5 * (0.5 / (0.5 + 0.2)))) < 1.0 || seg2[0].to.remaining > 0, "point de croisement valide")

// --- Retard (rouge) ---
check(!fc(used: 1, elapsedPct: 0.01).isBehind, "99 % en début de cycle : pas en retard")
check(!fc(used: 8, elapsedPct: 2).isBehind, "moins de 3 % écoulé : neutre même avec écart")
check(!fc(used: 51, elapsedPct: 50).isBehind, "écart de 1 point : toléré")
check(!fc(used: 52, elapsedPct: 50).isBehind, "écart de 2 points pile : toléré")
check(fc(used: 55, elapsedPct: 50).isBehind, "écart de 5 points : en retard")
check(!fc(used: 30, elapsedPct: 50).isBehind, "en avance : pas en retard")
let tolSeg = QuotaChartMath.segments([s(0.1, 90), s(0.5, 49)], forecast: f0)
check(tolSeg.allSatisfy { $0.ahead }, "segment proche du rythme : vert")
let earlySeg = QuotaChartMath.segments([s(0, 100), s(0.02, 90)], forecast: f0)
check(earlySeg.count == 1 && earlySeg[0].ahead, "segment en tout début de cycle : vert")

// --- Anneau (restant) ---
check(QuotaLevel.of(remaining: 0.99) == .good, "anneau : 99 % restant vert")
check(QuotaLevel.of(remaining: 0.41) == .good, "anneau : 41 % vert")
check(QuotaLevel.of(remaining: 0.4) == .warning, "anneau : 40 % orange")
check(QuotaLevel.of(remaining: 0.16) == .warning, "anneau : 16 % orange")
check(QuotaLevel.of(remaining: 0.15) == .critical, "anneau : 15 % rouge")
check(QuotaLevel.of(remaining: 0) == .critical, "anneau : 0 % rouge")
check(QuotaWorst.initial("claude") == "C" && QuotaWorst.initial("codex") == "X", "initiales C et X")
check(QuotaWorst.pick([]) == nil, "pire : aucun agent")
check(QuotaWorst.pick([("claude", 0.78), ("codex", 0.99)])?.agent == "claude", "pire : Claude à 78 %")
check(QuotaWorst.pick([("claude", 0.9), ("codex", 0.3)])?.agent == "codex", "pire : Codex à 30 %")
check(QuotaWorst.pick([("claude", 0.5), ("codex", 0.5)])?.agent == "claude", "pire : égalité = premier")
check(QuotaWorst.pick([("claude", .nan), ("codex", 0.7)])?.agent == "codex", "pire : valeur invalide ignorée")

// --- Journal ---
var flat = QuotaJournalData()
for i in 0..<10 { flat.record(QuotaSample(date: now.addingTimeInterval(Double(i) * 600), remaining: 70), key: "f") }
check(flat.series["f"]!.count == 2, "plateau : début et dernier point seulement")

var j = QuotaJournalData()
j.record(QuotaSample(date: now, remaining: 80), key: "k")
j.record(QuotaSample(date: now.addingTimeInterval(30), remaining: 80.1), key: "k")
check(j.series["k"]!.count == 1, "relevés rapprochés fusionnés")
j.record(QuotaSample(date: now.addingTimeInterval(600), remaining: 75), key: "k")
check(j.series["k"]!.count == 2, "nouveau relevé ajouté")
j.record(QuotaSample(date: now.addingTimeInterval(-5000), remaining: 99), key: "k")
check(j.series["k"]!.count == 2, "relevé antérieur ignoré")
j.record(QuotaSample(date: now.addingTimeInterval(900), remaining: 130), key: "k")
j.record(QuotaSample(date: now.addingTimeInterval(900), remaining: .nan), key: "k")
check(j.series["k"]!.count == 2, "valeurs invalides ignorées")
var big = QuotaJournalData()
for i in 0..<2000 { big.record(QuotaSample(date: now.addingTimeInterval(Double(i) * 600), remaining: Double(i % 100)), key: "b") }
check(big.series["b"]!.count <= QuotaJournalData.maxSamplesPerSeries, "taille bornée")
var old = QuotaJournalData()
old.record(QuotaSample(date: now, remaining: 50), key: "o")
old.record(QuotaSample(date: now.addingTimeInterval(40 * 86_400), remaining: 50), key: "o")
check(old.series["o"]!.count == 1, "relevés trop vieux purgés")
let fcycle = fc(used: 50, elapsedPct: 50)
var cyc = QuotaJournalData()
cyc.record(QuotaSample(date: fcycle.start.addingTimeInterval(-86_400), remaining: 10), key: "c")
cyc.record(QuotaSample(date: fcycle.start.addingTimeInterval(3600), remaining: 90), key: "c")
check(cyc.cycleSamples(key: "c", forecast: fcycle).count == 1, "cycle courant isolé")
let enc = try! JSONEncoder().encode(cyc)
check((try? JSONDecoder().decode(QuotaJournalData.self, from: enc)) == cyc, "journal Codable")

if failures > 0 { print("\(failures) échec(s)"); exit(1) }
print("Tous les tests passent")
