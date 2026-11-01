//
//  ChatView.swift
//  Notchy
//
//  Onglet Chat : le chat qui galope selon le CPU, puis un moniteur système (CPU global et par cœur,
//  mémoire, pression, processus les plus gourmands). Les relevés ne tournent que tant que l'onglet est visible.
//

import NotchyCat
import SwiftUI

struct ChatView: View {
    @StateObject private var model = SystemMonitorModel()

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            summary.frame(width: 210)
            processes.frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    // MARK: Résumé

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                CatView(animator: CatController.shared.animator, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(percent(model.snapshot?.totalLoad)).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text("CPU").font(.caption2).foregroundStyle(.secondary)
                }
            }
            coreBars
            memory
        }
    }

    private var coreBars: some View {
        let loads = model.snapshot?.coreLoads ?? []
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(loads.enumerated()), id: \.offset) { _, load in
                ZStack(alignment: .bottom) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(color(for: load)).frame(height: max(2, 26 * load))
                }
                .frame(height: 26)
            }
            if loads.isEmpty { Color.clear.frame(height: 26) }
        }
        .animation(.smooth(duration: 0.4), value: loads)
        .help("Charge de chaque cœur")
    }

    private var memory: some View {
        let s = model.snapshot
        let used = Double(s?.memoryUsed ?? 0), total = Double(max(1, s?.memoryTotal ?? 1))
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Mémoire").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(gigabytes(s?.memoryUsed)) / \(gigabytes(s?.memoryTotal))").font(.caption).monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(pressureColor(s?.pressure)).frame(width: geo.size.width * min(1, used / total))
                }
            }
            .frame(height: 6)
            HStack {
                Circle().fill(pressureColor(s?.pressure)).frame(width: 6, height: 6)
                Text("Pression \(pressureLabel(s?.pressure))").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("\(gigabytes(s?.memoryFree)) libres").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    // MARK: Processus

    private var processes: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Processus").frame(maxWidth: .infinity, alignment: .leading)
                Text("CPU").frame(width: 54, alignment: .trailing)
                Text("Mémoire").frame(width: 70, alignment: .trailing)
            }
            .font(.caption2).foregroundStyle(.secondary).padding(.bottom, 3)
            let rows = displayedProcesses
            ForEach(rows) { p in
                HStack {
                    Text(p.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Text(String(format: "%.1f %%", p.cpu)).frame(width: 54, alignment: .trailing)
                        .foregroundStyle(p.cpu > 50 ? Color.orange : Color.primary)
                    Text(megabytes(p.memoryBytes)).frame(width: 70, alignment: .trailing).foregroundStyle(.secondary)
                }
                .font(.system(size: 11)).monospacedDigit().frame(height: 16)
            }
            if rows.isEmpty {
                Text("Lecture en cours…").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
    }

    private var displayedProcesses: [ProcessStat] {
        let rows = model.snapshot?.processes ?? []
        #if DEBUG
        // Mode démo : noms génériques, pour ne pas montrer les vrais processus de la machine.
        if DemoMode.isOn {
            let names = ["Éditeur de code", "Navigateur", "Terminal", "Xcode", "Notchy", "Musique", "Notes", "Aperçu"]
            return rows.enumerated().map { index, process in
                var copy = process
                copy.name = names[index % names.count]
                return copy
            }
        }
        #endif
        return rows
    }

    // MARK: Formats

    private func percent(_ v: Double?) -> String { v.map { String(format: "%.0f %%", $0 * 100) } ?? "…" }

    private func gigabytes(_ b: UInt64?) -> String {
        String(format: "%.1f Go", Double(b ?? 0) / 1_073_741_824)
    }

    private func megabytes(_ b: UInt64) -> String {
        b >= 1_073_741_824 ? String(format: "%.1f Go", Double(b) / 1_073_741_824) : String(format: "%.0f Mo", Double(b) / 1_048_576)
    }

    private func color(for load: Double) -> Color {
        load > 0.8 ? .red : load > 0.5 ? .orange : Color(red: 0.20, green: 0.74, blue: 0.52)
    }

    private func pressureColor(_ p: MemoryPressure?) -> Color {
        switch p ?? .normal {
        case .normal: Color(red: 0.20, green: 0.74, blue: 0.52)
        case .warning: .orange
        case .critical: .red
        }
    }

    private func pressureLabel(_ p: MemoryPressure?) -> String {
        switch p ?? .normal {
        case .normal: "normale"
        case .warning: "élevée"
        case .critical: "critique"
        }
    }
}
