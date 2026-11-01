//
//  CaptureView.swift
//  Notchy
//
//  Onglet Capture : dernière capture en grand, les précédentes en miniatures, actions rapides.
//

import AppKit
import CaptureCore
import Defaults
import KeyboardShortcuts
import SwiftUI

struct CaptureView: View {
    @ObservedObject private var module = CaptureModule.shared
    @State private var selectedID: CaptureItem.ID?

    private var current: CaptureItem? {
        module.items.first { $0.id == selectedID } ?? module.items.first
    }

    var body: some View {
        VStack(spacing: 4) {
            if let item = current {
                HStack(alignment: .top, spacing: 12) {
                    preview(item)
                    details(item)
                }
                if module.items.count > 1 { strip }
            } else {
                emptyState
            }
            if let notice = module.notice {
                Text(notice).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: module.items.first?.id) { _, new in selectedID = new }
    }

    // MARK: Aperçu et glisser sortant

    private func preview(_ item: CaptureItem) -> some View {
        Image(nsImage: item.image)
            .resizable().scaledToFit()
            .frame(width: 190, height: 112)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.07)))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.15), lineWidth: 1))
            .onDrag { NSItemProvider(object: item.fileURL as NSURL) }
            .help("Glisse la capture vers une app, le Finder ou un mail")
    }

    private func details(_ item: CaptureItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(Int(item.pixelSize.width)) × \(Int(item.pixelSize.height)) px · \(Self.time(item.date))")
                .font(.caption).foregroundStyle(.secondary)
            textArea(item)
            HStack(spacing: 6) {
                action("Copier", "doc.on.doc") { module.copyImage(of: item) }
                action(item.savedURL == nil ? "Enregistrer" : "Révéler", item.savedURL == nil ? "square.and.arrow.down" : "folder") {
                    item.savedURL == nil ? module.save(item) : module.revealSaved(item)
                }
                action("Dépôt", "tray.and.arrow.down") { module.sendToDepot(item) }
                maskAction(item)
                if item.ocrText == nil {
                    action(item.ocrRunning ? "Lecture..." : "Texte", "text.viewfinder") {
                        Task { await module.recognize(item.id, copy: true) }
                    }
                    .disabled(item.ocrRunning)
                } else {
                    action("Copier texte", "text.quote") { module.copyText(of: item) }
                }
                Spacer(minLength: 0)
                Button { module.remove(item) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Retirer")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func maskAction(_ item: CaptureItem) -> some View {
        let title = item.maskRunning ? "Analyse..." : (item.maskedCount ?? 0) > 0 ? "Masqué" : "Masquer"
        action(title, "eye.slash") { Task { await module.maskSensitive(item.id) } }
            .disabled(item.maskRunning)
            .help("Noircit e-mails, téléphones, IBAN et clés avant de copier ou enregistrer")
    }

    @ViewBuilder
    private func textArea(_ item: CaptureItem) -> some View {
        Group {
            if let text = item.ocrText {
                Text(OCRText.preview(text, limit: 150)).foregroundStyle(.primary)
            } else {
                Text("Pas de texte lu. \"Texte\" lance la reconnaissance et copie le résultat.").foregroundStyle(.tertiary)
            }
        }
        .font(.system(size: 11)).lineLimit(3)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
    }

    private func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol).font(.system(size: 11, weight: .medium)).labelStyle(.iconOnly).fixedSize()
        }
        .buttonStyle(.plain)
        .help(title)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.1)))
    }

    private var strip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(module.items) { item in
                    Image(nsImage: item.image).resizable().scaledToFill()
                        .frame(width: 44, height: 28).clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.accentColor.opacity(item.id == current?.id ? 0.9 : 0), lineWidth: 1.5))
                        .onTapGesture { selectedID = item.id }
                }
            }
        }
        .scrollIndicators(.hidden).frame(height: 30)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "viewfinder").font(.title2).foregroundStyle(.secondary)
            Text(module.isSelecting ? "Sélectionne une zone..." : "Aucune capture")
                .font(.callout).foregroundStyle(.secondary)
            Text("\(shortcutText(.captureArea)) capture une zone, \(shortcutText(.captureText)) lit son texte.")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func shortcutText(_ name: KeyboardShortcuts.Name) -> String {
        KeyboardShortcuts.getShortcut(for: name)?.description ?? "(aucun raccourci)"
    }

    private static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }
}
