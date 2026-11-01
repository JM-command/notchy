//
//  RecorderView.swift
//  Notchy
//
//  Onglet Enregistreur : démarrer, pause, arrêter, puis le fichier MP4 avec ses actions.
//

import AppKit
import KeyboardShortcuts
import RecorderCore
import RecorderKit
import SwiftUI

struct RecorderView: View {
    @ObservedObject private var module = RecorderModule.shared
    @ObservedObject private var timer = RecorderModule.shared.timer

    var body: some View {
        Group {
            switch module.state {
            case .idle, .preparing: setup
            case .recording, .paused, .finishing: running
            case .finished(let url): finished(url)
            case .failed(let message): failure(message)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Avant

    private var setup: some View {
        HStack(spacing: 18) {
            VStack(spacing: 6) {
                Button { module.toggle() } label: {
                    ZStack {
                        Circle().fill(Color.red.opacity(0.9)).frame(width: 56, height: 56)
                        if module.state == .preparing {
                            ProgressView().controlSize(.small)
                        } else {
                            Circle().fill(Color.white).frame(width: 20, height: 20)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(module.state == .preparing)
                Text(module.state == .preparing ? "Préparation..." : "Enregistrer")
                    .font(.system(size: 11, weight: .medium))
                Text(shortcutText).font(.caption2).foregroundStyle(.tertiary)
                Button { module.toggle(gif: true) } label: {
                    Label("GIF", systemImage: "photo.stack").font(.system(size: 10, weight: .semibold)).fixedSize()
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain).disabled(module.state == .preparing)
                .help("Enregistrer directement en GIF (\(gifShortcutText))")
            }
            VStack(alignment: .leading, spacing: 8) {
                cameraMenu
                audioMenu
                if module.settings.cameraEnabled {
                    HStack(spacing: 6) {
                        Picker("", selection: $module.settings.bubbleSize) {
                            ForEach(BubbleSize.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 96)
                        toggle("Miroir", "arrow.left.and.right.righttriangle.left.righttriangle.right", $module.settings.mirror)
                    }
                }
            }
            if let notice = module.notice {
                Text(notice).font(.caption).foregroundStyle(.secondary).frame(maxWidth: 160, alignment: .leading)
            }
        }
    }

    private var cameraMenu: some View {
        Menu {
            Picker("Caméra", selection: Binding(get: { module.cameraTag }, set: { module.cameraTag = $0 })) {
                Text("Aucune caméra").tag(DeviceSelection.noneTag)
                Text("Caméra par défaut").tag(DeviceSelection.defaultTag)
                ForEach(module.cameras) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
        } label: {
            chip(module.cameraTitle, module.settings.cameraEnabled ? "camera.fill" : "camera", active: module.settings.cameraEnabled)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .onAppear { module.refreshDevices() }
    }

    private var audioMenu: some View {
        Menu {
            Picker("Source", selection: $module.settings.audioMode) {
                ForEach(AudioSourceMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            if module.settings.audioMode.usesMicrophone {
                Divider()
                Picker("Micro", selection: Binding(get: { module.microphoneTag }, set: { module.microphoneTag = $0 })) {
                    Text("Micro par défaut").tag(DeviceSelection.defaultTag)
                    ForEach(module.microphones) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.inline)
            }
        } label: {
            let mode = module.settings.audioMode
            chip(mode == .microphone ? module.microphoneTitle : mode.title,
                 mode == .none ? "mic.slash" : (mode == .system ? "speaker.wave.2.fill" : "mic.fill"), active: mode != .none)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }

    private func chip(_ title: String, _ symbol: String, active: Bool) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.tail).frame(maxWidth: 150, alignment: .leading).fixedSize()
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Capsule().fill(active ? Color.accentColor.opacity(0.85) : Color.white.opacity(0.1)))
    }

    private func toggle(_ title: String, _ symbol: String, _ binding: Binding<Bool>) -> some View {
        Button { binding.wrappedValue.toggle() } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .medium)).lineLimit(1).fixedSize()
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(Capsule().fill(binding.wrappedValue ? Color.accentColor.opacity(0.85) : Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }

    // MARK: Pendant

    private var running: some View {
        HStack(spacing: 22) {
            HStack(spacing: 8) {
                Circle().fill(module.state == .recording ? Color.red : Color.orange).frame(width: 9, height: 9)
                Text(timer.text)
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                    .foregroundStyle(module.state == .paused ? .secondary : .primary)
            }
            if module.state == .finishing {
                if let value = module.gifProgress {
                    ProgressView(value: value).frame(width: 90)
                    Text("Conversion GIF \(Int(value * 100)) %").font(.callout).foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small)
                    Text("Finalisation...").font(.callout).foregroundStyle(.secondary)
                }
            } else {
                round(module.state == .paused ? "play.fill" : "pause.fill", module.state == .paused ? "Reprendre" : "Pause") {
                    module.state == .paused ? module.resume() : module.pause()
                }
                round("stop.fill", "Arrêter", tint: .red) { module.toggle() }
            }
        }
    }

    private func round(_ symbol: String, _ help: String, tint: Color = .white, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Image(systemName: symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(tint == .red ? .white : .primary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(tint == .red ? Color.red.opacity(0.9) : Color.white.opacity(0.14)))
        }
        .buttonStyle(.plain).help(help)
    }

    // MARK: Après

    private func finished(_ url: URL) -> some View {
        let isGif = url.pathExtension.lowercased() == "gif"
        return HStack(alignment: .top, spacing: 12) {
            Group {
                if let image = module.thumbnail {
                    Image(nsImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: isGif ? "photo.stack" : "film").font(.title).foregroundStyle(.secondary)
                }
            }
            .frame(width: 190, height: 112)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.07)))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.15), lineWidth: 1))
            .onDrag { NSItemProvider(object: url as NSURL) }
            .help("Glisse le fichier vers une app, le Finder ou un mail")
            VStack(alignment: .leading, spacing: 8) {
                Text(url.lastPathComponent).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                Text(isGif ? gifDetail(module.gifResult, url) : "\(RecordingClock.format(module.lastDuration)) · \(Self.size(of: url))")
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    action("Ouvrir", "play.rectangle") { module.open(url) }
                    action("Révéler", "folder") { module.reveal(url) }
                    action("Dépôt", "tray.and.arrow.down") { module.sendToDepot(url) }
                    if !isGif { gifButton(url) }
                }
                if !isGif, let gif = module.gifResult { gifRow(gif) }
                if let error = module.gifError { Text(error).font(.caption2).foregroundStyle(.orange).lineLimit(2) }
                HStack(spacing: 6) {
                    action("Nouveau", "record.circle") { module.dismissResult() }
                }
            }
        }
    }

    @ViewBuilder
    private func gifButton(_ url: URL) -> some View {
        if let value = module.gifProgress {
            HStack(spacing: 5) {
                ProgressView(value: value).frame(width: 46)
                Button { module.cancelGif() } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Annuler la conversion")
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.1)))
        } else {
            action("GIF", "photo.stack") { module.convertToGif(url) }
                .help("Convertir en GIF (\(module.settings.gifFPS.title), \(module.settings.gifWidth.title) max)")
        }
    }

    private func gifRow(_ gif: GifExportResult) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "photo.stack").font(.system(size: 11)).foregroundStyle(.secondary)
            Text("\(gif.url.lastPathComponent) · \(gifDetail(gif, gif.url))").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            action("Révéler", "folder") { module.reveal(gif.url) }
            action("Dépôt", "tray.and.arrow.down") { module.sendToDepot(gif.url) }
        }
        .onDrag { NSItemProvider(object: gif.url as NSURL) }
        .help("Glisse le GIF vers une app, le Finder ou un mail")
    }

    private func gifDetail(_ gif: GifExportResult?, _ url: URL) -> String {
        guard let gif else { return Self.size(of: url) }
        return "\(gif.frames) images · \(gif.width)×\(gif.height) · \(ByteCountFormatter.string(fromByteCount: gif.bytes, countStyle: .file))"
    }

    private func action(_ title: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol).font(.system(size: 11, weight: .medium)).labelStyle(.titleAndIcon).lineLimit(1).fixedSize()
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.1)))
    }

    private func failure(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(.orange)
            Text(message).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(5)
            HStack(spacing: 6) {
                switch module.screenIssue {
                case .denied:
                    action("Ouvrir Réglages", "gearshape") { module.openScreenSettings() }
                    action("Réessayer", "arrow.clockwise") { module.retryAfterFailure() }
                case .granted:
                    action("Enregistrer", "record.circle") { module.retryAfterFailure() }
                case .needsRestart:
                    action("Relancer", "arrow.triangle.2.circlepath") { module.relaunchApp() }
                    action("Ouvrir Réglages", "gearshape") { module.openScreenSettings() }
                case nil:
                    action("OK", "checkmark") { module.dismissResult() }
                }
            }
        }
        .padding(.horizontal, 24)
    }

    private var shortcutText: String {
        KeyboardShortcuts.getShortcut(for: .recorderToggle)?.description ?? "(aucun raccourci)"
    }

    private var gifShortcutText: String {
        KeyboardShortcuts.getShortcut(for: .recorderGifToggle)?.description ?? "aucun raccourci"
    }

    private static func size(of url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

/// Minuteur dans la barre fermée pendant l'enregistrement.
struct RecorderTimerBadge: View {
    @ObservedObject private var module = RecorderModule.shared
    @ObservedObject private var timer = RecorderModule.shared.timer

    var body: some View {
        HStack(spacing: 3) {
            Circle().fill(module.state == .paused ? Color.orange : Color.red).frame(width: 5, height: 5)
            Text(timer.text)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .help("Enregistrement en cours")
    }
}
