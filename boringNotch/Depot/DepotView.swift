//
//  DepotView.swift
//  Notchy
//
//  Onglet Dépôt : les derniers éléments déposés, à reprendre en les glissant hors de la notch.
//

import DepotCore
import SwiftUI

struct DepotView: View {
    @ObservedObject private var controller = DepotController.shared
    @State private var confirmClear = false

    var body: some View {
        VStack(spacing: 6) {
            if controller.items.isEmpty {
                emptyState
            } else {
                HStack(spacing: 8) {
                    summary
                    Spacer(minLength: 0)
                    clearButton
                }
                .padding(.horizontal, 4)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(controller.items) { item in
                            DepotCard(item: item, controller: controller)
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
            if controller.isOverLimit {
                Text("Le dépôt dépasse 2 Go (\(Self.sizeText(controller.totalSize))). Retire des éléments ou réduis la durée de conservation.")
                    .font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
            if controller.pendingRemoval != nil {
                HStack(spacing: 8) {
                    Text("Élément retiré").font(.caption).foregroundStyle(.secondary)
                    Button("Annuler") { controller.undoRemoval() }
                        .buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                }
            }
            if let error = controller.lastError {
                Text(error).font(.caption).foregroundStyle(.red).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.accentColor.opacity(controller.isTargeted ? 0.9 : 0), lineWidth: 2)
                .allowsHitTesting(false)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down").font(.title2).foregroundStyle(.secondary)
            Text("Glisse un fichier, une image ou du texte ici")
                .font(.callout).foregroundStyle(.secondary)
            Text("Notchy en garde une copie, tu la reprends en la glissant ailleurs.")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(.quaternary)
        )
    }

    private var summary: some View {
        Text("\(controller.items.count) élément\(controller.items.count > 1 ? "s" : "") · \(Self.sizeText(controller.totalSize))")
            .font(.caption).foregroundStyle(.secondary)
    }

    private var clearButton: some View {
        Button(confirmClear ? "Confirmer" : "Tout vider") {
            if confirmClear {
                controller.clearAll()
                confirmClear = false
            } else {
                confirmClear = true
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    confirmClear = false
                }
            }
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.medium))
        .foregroundStyle(confirmClear ? Color.red : Color.secondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    static func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

private struct DepotCard: View {
    let item: DepotItem
    @ObservedObject var controller: DepotController
    @State private var hovering = false

    var body: some View {
        let selected = controller.selection.contains(item.id)
        VStack(spacing: 4) {
            Image(nsImage: controller.thumbnail(for: item))
                .resizable().scaledToFit()
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(item.fileName)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(2).truncationMode(.middle).multilineTextAlignment(.center)
                .frame(height: 28, alignment: .top)
            Text("\(DepotView.sizeText(item.size)) · \(Self.timeText(item.addedAt))")
                .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .frame(width: 96)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(selected ? 0.18 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor.opacity(selected ? 0.9 : 0), lineWidth: 1.5))
        .overlay { DepotItemDragSource(item: item, controller: controller) }
        .overlay(alignment: .topTrailing) {
            Button {
                withAnimation(.smooth(duration: 0.25)) { controller.removeWithUndo(item) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.black.opacity(0.75)))
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.5))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .accessibilityLabel("Retirer du Dépôt")
            .help("Retirer du Dépôt")
        }
        .onHover { hovering = $0 }
        .help(item.fileName)
        .task { await controller.loadThumbnail(for: item) }
    }

    private static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "d MMM"
        return formatter.string(from: date)
    }
}
