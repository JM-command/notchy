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

if failures > 0 { print("\(failures) échec(s)"); exit(1) }
print("Tous les tests passent")
