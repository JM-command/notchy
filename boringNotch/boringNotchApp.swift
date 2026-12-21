//
//  boringNotchApp.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//

import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI
import ScreenTools

@main
struct DynamicNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Default(.menubarIcon) var showMenuBarIcon
    @Default(.islandEnabled) private var islandEnabled
    @ObservedObject private var recording = RecordingMode.shared
    @Environment(\.openWindow) var openWindow

    var body: some Scene {
        MenuBarExtra(
            "Notchy",
            systemImage: recording.isOn ? "record.circle.fill" : "rectangle.topthird.inset.filled",
            isInserted: Binding(get: { showMenuBarIcon || recording.isOn || !islandEnabled }, set: { showMenuBarIcon = $0 })
        ) {
            // Coupe la notch et les demandes de Claude Code et Codex, garde captures et outils d'écran.
            Button(islandEnabled ? "Couper l'island" : "Rallumer l'island") { islandEnabled.toggle() }
            Divider()
            // Comme CleanShot : chaque capture avec sa touche affichée.
            Button("Capturer une zone") { CaptureModule.shared.run(.image) }
                .keyboardShortcut(.captureArea)
            Button("Capturer l'écran entier") { CaptureModule.shared.runFullscreen() }
                .keyboardShortcut(.captureFullscreen)
            Button("Capturer du texte") { CaptureModule.shared.run(.text) }
                .keyboardShortcut(.captureText)
            Button("Capture défilante") { CaptureModule.shared.runScroll() }
                .keyboardShortcut(.captureScroll)
            Button("Enregistrer l'écran") { RecorderModule.shared.toggle() }
                .keyboardShortcut(.recorderToggle)
            Divider()
            // Comme Presentify.
            Button("Dessiner à l'écran") { ScreenToolsModule.shared.controller.perform(.toggleDraw) }
                .keyboardShortcut(.screenDraw)
            Button("Spotlight") { ScreenToolsModule.shared.controller.perform(.toggleSpotlight) }
                .keyboardShortcut(.screenSpotlight)
            Button("Zoom") { ScreenToolsModule.shared.controller.perform(.toggleZoom) }
                .keyboardShortcut(.screenZoom)
            Button("Surligner le curseur") { ScreenToolsModule.shared.controller.perform(.toggleHighlight) }
                .keyboardShortcut(.screenHighlight)
            Divider()
            Button(recording.isOn ? "Arrêter le mode enregistrement" : "Mode enregistrement") {
                RecordingMode.shared.toggle()
            }
            .keyboardShortcut(.toggleRecordingMode)
            .disabled(!islandEnabled && !recording.isOn)
            Divider()
            Button("Réglages") {
                DispatchQueue.main.async {
                    SettingsWindowController.shared.showWindow()
                }
            }
            .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
            Divider()
            Button("Redémarrer Notchy") {
                ApplicationRelauncher.restart()
            }
            Button("Quitter", role: .destructive) {
                NSApplication.shared.terminate(self)
            }
            .keyboardShortcut(KeyEquivalent("Q"), modifiers: .command)
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var windows: [String: NSWindow] = [:] // UUID -> NSWindow
    var viewModels: [String: BoringViewModel] = [:] // UUID -> BoringViewModel
    var window: NSWindow?
    let vm: BoringViewModel = .init()
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    var timer: Timer?
    var closeNotchTask: Task<Void, Never>?
    private var previousScreens: [NSScreen]?
    private var screenLockedObserver: Any?
    private var screenUnlockedObserver: Any?
    private var isScreenLocked: Bool = false
    private var windowScreenDidChangeObserver: Any?
    private var moduleObservers = Set<AnyCancellable>()
    private let depotWatcher = DepotDragWatcher()
    private var dragOpenedModels: [BoringViewModel] = []

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    /// Démarre ou arrête chaque module selon ses réglages.
    @MainActor
    private func applyModules() {
        // Island coupée : seuls captures, enregistreur et outils d'écran tournent. Les hooks ne trouvent plus
        // le socket et rendent la main au terminal.
        let island = Defaults[.islandEnabled]
        if !island { closeAllNotches() }
        if island, Defaults[.moduleSessions] { SessionsController.shared.start() } else { SessionsController.shared.stop() }
        if island, Defaults[.moduleUsage] { UsageStore.shared.start() } else { UsageStore.shared.stop() }
        RecorderModule.shared.onResult = { [weak self] in self?.openNotchForRecorder() }
        if Defaults[.moduleRecorder] { RecorderModule.shared.start() } else { RecorderModule.shared.stop() }
        if island, Defaults[.moduleChat] { CatController.shared.start() } else { CatController.shared.stop() }
        if Defaults[.moduleScreenTools] { ScreenToolsModule.shared.start() } else { ScreenToolsModule.shared.stop() }
        if island, Defaults[.moduleDepot] {
            DepotController.shared.start()
            depotWatcher.onEnter = { [weak self] screen in self?.openNotchForDrag(on: screen) }
            depotWatcher.onEnd = { [weak self] in self?.closeNotchesOpenedByDrag() }
            depotWatcher.start()
        } else {
            depotWatcher.stop()
            DepotController.shared.stop()
        }
        CaptureModule.shared.onResult = { [weak self] in self?.openNotchForCapture() }
        if Defaults[.moduleCapture] { CaptureModule.shared.start() } else { CaptureModule.shared.stop() }
        let tabsOn = enabledTabs().map(\.view)
        if let first = tabsOn.first, !tabsOn.contains(coordinator.currentView) { coordinator.currentView = first }
    }

    /// Hooks de test (build Debug uniquement) : pilotage par notifications distribuées.
    private func installDebugHooks() {
        #if DEBUG
        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: .init("ch.irixia.notchy.debug.toggleRecording"), object: nil, queue: .main) { _ in
            Task { @MainActor in RecordingMode.shared.toggle() }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.openNotch"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                for target in (Defaults[.showOnAllDisplays] ? Array(self.viewModels.values) : [self.vm]) { target.open() }
            }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.settings"), object: nil, queue: .main) { _ in
            Task { @MainActor in SettingsWindowController.shared.showWindow() }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.closeNotch"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                for target in (Defaults[.showOnAllDisplays] ? Array(self.viewModels.values) : [self.vm]) { target.close() }
            }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.chatTab"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.coordinator.currentView = .chat
                for target in (Defaults[.showOnAllDisplays] ? Array(self?.viewModels.values ?? [:].values) : [self?.vm].compactMap { $0 }) { target.refreshOpenHeight() }
            }
        }
        // Captures : ouvre un onglet par son nom, et choisit la vue Usage (general, claude, codex).
        center.addObserver(forName: .init("ch.irixia.notchy.debug.tab"), object: nil, queue: .main) { [weak self] note in
            let name = note.userInfo?["name"] as? String ?? ""
            let usage = note.userInfo?["usage"] as? String
            Task { @MainActor in
                let views: [String: NotchViews] = [
                    "sessions": .sessions, "usage": .usage, "depot": .depot,
                    "recorder": .recorder, "capture": .capture, "chat": .chat,
                ]
                guard let self, let view = views[name] else { return }
                if let usage { UsageStore.shared.selection = usage }
                self.coordinator.currentView = view
                for target in (Defaults[.showOnAllDisplays] ? Array(self.viewModels.values) : [self.vm]) { target.refreshOpenHeight() }
            }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.depotTab"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.coordinator.currentView = .depot
                for target in (Defaults[.showOnAllDisplays] ? Array(self?.viewModels.values ?? [:].values) : [self?.vm].compactMap { $0 }) { target.refreshOpenHeight() }
            }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.depotDrop"), object: nil, queue: .main) { note in
            let kind = note.userInfo?["kind"] as? String ?? ""
            let value = note.userInfo?["value"] as? String ?? ""
            Task { @MainActor in
                let provider: NSItemProvider?
                switch kind {
                case "file": provider = NSItemProvider(contentsOf: URL(fileURLWithPath: value))
                case "text": provider = NSItemProvider(object: value as NSString)
                case "image": provider = NSImage(contentsOfFile: value).map { NSItemProvider(object: $0) }
                default: provider = nil
                }
                if let provider { DepotController.shared.ingest([provider]) }
            }
        }
        // Capture de test : fabrique une image avec du texte, passe par le vrai pipeline (fichier, OCR, notch).
        center.addObserver(forName: .init("ch.irixia.notchy.debug.captureDemo"), object: nil, queue: .main) { note in
            let mode = note.userInfo?["mode"] as? String ?? "image"
            let text = note.userInfo?["text"] as? String ?? "Bonjour Notchy\nCapture et OCR 2026"
            let mask = note.userInfo?["mask"] as? String == "1"
            Task { @MainActor in
                if let image = mode == "scroll" ? CaptureModule.demoScrollImage() : CaptureModule.demoImage(text: text, fontSize: CGFloat(Double(note.userInfo?["size"] as? String ?? "") ?? 56)) {
                    await CaptureModule.shared.ingest(image, mode: mode == "text" ? .text : .image)
                    if mask, let id = CaptureModule.shared.items.first?.id { await CaptureModule.shared.maskSensitive(id) }
                }
            }
        }
        // Capture de démonstration depuis un fichier image fourni (captures du site).
        center.addObserver(forName: .init("ch.irixia.notchy.debug.captureFile"), object: nil, queue: .main) { note in
            guard let path = note.userInfo?["path"] as? String else { return }
            Task { @MainActor in
                if let cg = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    await CaptureModule.shared.ingest(cg, mode: .image)
                }
            }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.describe"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                let lines = (self?.window.map { [$0] } ?? []).map { "notch window=\($0.windowNumber) sharingType=\($0.sharingType == .none ? "none" : $0.sharingType == .readOnly ? "readOnly" : "readWrite") hideDefault=\(Defaults[.hideFromScreenRecording]) visible=\($0.isVisible) frame=\(NSStringFromRect($0.frame))" }
                try? ((lines + [ScreenToolsModule.shared.controller.describe(), "recording=\(RecordingMode.shared.isOn)"]).joined(separator: "\n")).write(toFile: "/tmp/notchy-describe.txt", atomically: true, encoding: .utf8)
            }
        }
        center.addObserver(forName: .init("ch.irixia.notchy.debug.tool"), object: nil, queue: .main) { note in
            let name = note.userInfo?["tool"] as? String ?? ""
            Task { @MainActor in
                if let tool = ScreenTool(rawValue: name) { ScreenToolsModule.shared.controller.activate(tool) }
                else { ScreenToolsModule.shared.controller.deactivate() }
            }
        }
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        ScreenToolsModule.shared.stop()
        SessionsController.shared.stop()
        CatController.shared.stop()
        NotificationCenter.default.removeObserver(self)
        if let observer = screenLockedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            screenLockedObserver = nil
        }
        if let observer = screenUnlockedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            screenUnlockedObserver = nil
        }
        cleanupWindows()
    }

    /// Après un clic sur une session : la notch laisse la place au terminal.
    @MainActor
    func closeAllNotches() {
        for target in [vm] + Array(viewModels.values) where target.notchState == .open {
            target.close()
        }
    }

    /// Une permission attend une réponse : ouvre la notch sur l'onglet Sessions (écran principal en multi-écrans).
    @MainActor
    func openNotchForPermission() {
        // Pendant l'enregistrement la notch est retirée de l'écran : la demande reste en attente.
        guard !RecordingMode.shared.isOn, Defaults[.islandEnabled] else { return }
        coordinator.currentView = .sessions
        let targets: [BoringViewModel]
        if Defaults[.showOnAllDisplays] {
            let main = NSScreen.main?.displayUUID.flatMap { viewModels[$0] }
            targets = main.map { [$0] } ?? Array(viewModels.values)
        } else {
            targets = [vm]
        }
        for target in targets where target.notchState == .closed {
            withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { target.open() }
        }
    }

    /// Une capture est prête : la notch s'ouvre sur l'onglet Capture (écran principal en multi-écrans).
    @MainActor
    func openNotchForCapture() {
        guard Defaults[.islandEnabled] else {
            // L'image est déjà dans le presse-papiers : seule une erreur mérite d'être montrée.
            if let notice = CaptureModule.shared.notice { showAlertWithoutIsland(notice) }
            return
        }
        guard !RecordingMode.shared.isOn else { return }
        coordinator.currentView = .capture
        let targets: [BoringViewModel]
        if Defaults[.showOnAllDisplays] {
            let main = NSScreen.main?.displayUUID.flatMap { viewModels[$0] }
            targets = main.map { [$0] } ?? Array(viewModels.values)
        } else {
            targets = [vm]
        }
        for target in targets where target.notchState == .closed {
            withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { target.open() }
        }
    }

    /// Island coupée : les erreurs normalement affichées dans la notch passent par une alerte.
    @MainActor
    func showAlertWithoutIsland(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Notchy"
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    /// Un contenu glissé entre dans la zone de la notch : elle s'ouvre sur l'onglet Dépôt.
    @MainActor
    func openNotchForDrag(on screen: NSScreen) {
        guard !RecordingMode.shared.isOn, Defaults[.islandEnabled], let uuid = screen.displayUUID else { return }
        let target: BoringViewModel?
        if Defaults[.showOnAllDisplays] {
            target = viewModels[uuid]
        } else {
            target = (window?.screen == screen) ? vm : nil
        }
        guard let target, target.notchState == .closed else { return }
        coordinator.currentView = .depot
        dragOpenedModels.append(target)
        withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { target.open() }
    }

    /// Glisser terminé sans dépôt : la notch ouverte par le glisser se referme si la souris est ailleurs.
    @MainActor
    func closeNotchesOpenedByDrag() {
        let models = dragOpenedModels
        dragOpenedModels = []
        guard !models.isEmpty else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            for model in models where model.notchState == .open && !model.isMouseHovering()
                && !SessionsController.shared.hasPendingInteraction {
                model.close()
            }
        }
    }

    @MainActor
    func onScreenLocked(_ notification: Notification) {
        isScreenLocked = true
        if !Defaults[.showOnLockScreen] {
            cleanupWindows()
        } else {
            enableSkyLightOnAllWindows()
        }
    }

    @MainActor
    func onScreenUnlocked(_ notification: Notification) {
        isScreenLocked = false
        if !Defaults[.showOnLockScreen] {
            adjustWindowPosition(changeAlpha: true)
        } else {
            disableSkyLightOnAllWindows()
        }
    }
    
    @MainActor
    private func enableSkyLightOnAllWindows() {
        if Defaults[.showOnAllDisplays] {
            windows.values.forEach { window in
                if let skyWindow = window as? BoringNotchSkyLightWindow {
                    skyWindow.enableSkyLight()
                }
            }
        } else {
            if let skyWindow = window as? BoringNotchSkyLightWindow {
                skyWindow.enableSkyLight()
            }
        }
    }
    
    @MainActor
    private func disableSkyLightOnAllWindows() {
        // Delay disabling SkyLight to avoid flicker during unlock transition
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            await MainActor.run {
                if Defaults[.showOnAllDisplays] {
                    self.windows.values.forEach { window in
                        if let skyWindow = window as? BoringNotchSkyLightWindow {
                            skyWindow.disableSkyLight()
                        }
                    }
                } else {
                    if let skyWindow = self.window as? BoringNotchSkyLightWindow {
                        skyWindow.disableSkyLight()
                    }
                }
            }
        }
    }

    private func cleanupWindows(shouldInvert: Bool = false) {
        let shouldCleanupMulti = shouldInvert ? !Defaults[.showOnAllDisplays] : Defaults[.showOnAllDisplays]
        
        if shouldCleanupMulti {
            windows.values.forEach { window in
                window.close()
                NotchSpaceManager.shared.notchSpace.windows.remove(window)
            }
            windows.removeAll()
            viewModels.removeAll()
        } else if let window = window {
            window.close()
            NotchSpaceManager.shared.notchSpace.windows.remove(window)
            if let obs = windowScreenDidChangeObserver {
                NotificationCenter.default.removeObserver(obs)
                windowScreenDidChangeObserver = nil
            }
            self.window = nil
        }
    }

    private func createBoringNotchWindow(for screen: NSScreen, with viewModel: BoringViewModel) -> NSWindow {
        let rect = NSRect(x: 0, y: 0, width: windowSize.width, height: windowSize.height)
        let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel, .utilityWindow, .hudWindow]
        
        let window = BoringNotchSkyLightWindow(contentRect: rect, styleMask: styleMask, backing: .buffered, defer: false)
        
        // Enable SkyLight only when screen is locked
        if isScreenLocked {
            window.enableSkyLight()
        } else {
            window.disableSkyLight()
        }

        window.contentView = NSHostingView(
            rootView: ContentView()
                .environmentObject(viewModel)
        )

        if !RecordingMode.shared.isOn, Defaults[.islandEnabled] { window.orderFrontRegardless() }
        NotchSpaceManager.shared.notchSpace.windows.insert(window)

        return window
    }

    @MainActor
    private func positionWindow(_ window: NSWindow, on screen: NSScreen, changeAlpha: Bool = false) {
        if changeAlpha {
            window.alphaValue = 0
        }

        let screenFrame = screen.frame
        window.setFrameOrigin(
            NSPoint(
                x: screenFrame.origin.x + (screenFrame.width / 2) - window.frame.width / 2,
                y: screenFrame.origin.y + screenFrame.height - window.frame.height
            ))
        window.alphaValue = 1
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        migrateShortcutsToOptionLetters()
        migrateShortcutsToCleanShotPresentify()
        SessionsController.shared.onPermissionRequested = { [weak self] in self?.openNotchForPermission() }
        SessionsController.shared.onSessionFocused = { [weak self] in self?.closeAllNotches() }
        applyModules()
        Defaults.publisher(keys: .moduleSessions, .moduleUsage, .moduleChat, .moduleScreenTools, .moduleDepot, .moduleRecorder, .moduleCapture, .islandEnabled, options: [])
            .sink { [weak self] _ in Task { @MainActor in self?.applyModules() } }
            .store(in: &moduleObservers)

        KeyboardShortcuts.onKeyDown(for: .toggleRecordingMode) {
            Task { @MainActor in RecordingMode.shared.toggle() }
        }
        installDebugHooks()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenConfigurationDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            forName: Notification.Name.selectedScreenChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.adjustWindowPosition(changeAlpha: true)
                
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.notchHeightChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.adjustWindowPosition()
                
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.automaticallySwitchDisplayChanged, object: nil, queue: nil
        ) { [weak self] _ in
            guard let self = self, let window = self.window else { return }
            Task { @MainActor in
                window.alphaValue = self.coordinator.selectedScreenUUID == self.coordinator.preferredScreenUUID ? 1 : 0
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.showOnAllDisplaysChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.cleanupWindows(shouldInvert: true)
                self.adjustWindowPosition(changeAlpha: true)
            }
        }

        // Use closure-based observers for DistributedNotificationCenter and keep tokens for removal
        screenLockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(rawValue: "com.apple.screenIsLocked"),
            object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    self?.onScreenLocked(notification)
                }
        }

        screenUnlockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(rawValue: "com.apple.screenIsUnlocked"),
            object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    self?.onScreenUnlocked(notification)
                }
        }

        KeyboardShortcuts.onKeyDown(for: .toggleNotchOpen) { [weak self] in
            Task { [weak self] in
                guard let self = self, Defaults[.islandEnabled] else { return }

                let mouseLocation = NSEvent.mouseLocation

                var viewModel = self.vm

                if Defaults[.showOnAllDisplays] {
                    for screen in NSScreen.screens {
                        if screen.frame.contains(mouseLocation) {
                            if let uuid = screen.displayUUID, let screenViewModel = self.viewModels[uuid] {
                                viewModel = screenViewModel
                                break
                            }
                        }
                    }
                }

                self.closeNotchTask?.cancel()
                self.closeNotchTask = nil

                switch viewModel.notchState {
                case .closed:
                    await MainActor.run {
                        viewModel.open()
                    }

                    let task = Task { [weak viewModel] in
                        do {
                            try await Task.sleep(for: .seconds(3))
                            await MainActor.run {
                                viewModel?.close()
                            }
                        } catch { }
                    }
                    self.closeNotchTask = task
                case .open:
                    await MainActor.run {
                        viewModel.close()
                    }
                }
            }
        }

        if !Defaults[.showOnAllDisplays] {
            let viewModel = self.vm
            let window = createBoringNotchWindow(
                for: NSScreen.main ?? NSScreen.screens.first!, with: viewModel)
            self.window = window
            adjustWindowPosition(changeAlpha: true)
        } else {
            adjustWindowPosition(changeAlpha: true)
        }


        previousScreens = NSScreen.screens
    }

    func deviceHasNotch() -> Bool {
        if #available(macOS 12.0, *) {
            for screen in NSScreen.screens {
                if screen.safeAreaInsets.top > 0 {
                    return true
                }
            }
        }
        return false
    }

    @objc func screenConfigurationDidChange() {
        let currentScreens = NSScreen.screens

        let screensChanged =
            currentScreens.count != previousScreens?.count
            || Set(currentScreens.compactMap { $0.displayUUID })
                != Set(previousScreens?.compactMap { $0.displayUUID } ?? [])
            || Set(currentScreens.map { $0.frame }) != Set(previousScreens?.map { $0.frame } ?? [])

        previousScreens = currentScreens

        if screensChanged {
            DispatchQueue.main.async { [weak self] in
                self?.cleanupWindows()
                self?.adjustWindowPosition()
                
            }
        }
    }

    @objc func adjustWindowPosition(changeAlpha: Bool = false) {
        if Defaults[.showOnAllDisplays] {
            let currentScreenUUIDs = Set(NSScreen.screens.compactMap { $0.displayUUID })

            // Remove windows for screens that no longer exist
            for uuid in windows.keys where !currentScreenUUIDs.contains(uuid) {
                if let window = windows[uuid] {
                    window.close()
                    NotchSpaceManager.shared.notchSpace.windows.remove(window)
                    windows.removeValue(forKey: uuid)
                    viewModels.removeValue(forKey: uuid)
                }
            }

            // Create or update windows for all screens
            for screen in NSScreen.screens {
                guard let uuid = screen.displayUUID else { continue }
                
                if windows[uuid] == nil {
                    let viewModel = BoringViewModel(screenUUID: uuid)
                    let window = createBoringNotchWindow(for: screen, with: viewModel)

                    windows[uuid] = window
                    viewModels[uuid] = viewModel
                }

                if let window = windows[uuid], let viewModel = viewModels[uuid] {
                    positionWindow(window, on: screen, changeAlpha: changeAlpha)

                    if viewModel.notchState == .closed {
                        viewModel.close()
                    }
                }
            }
        } else {
            let selectedScreen: NSScreen

            if let preferredScreen = NSScreen.screen(withUUID: coordinator.preferredScreenUUID ?? "") {
                coordinator.selectedScreenUUID = coordinator.preferredScreenUUID ?? ""
                selectedScreen = preferredScreen
            } else if Defaults[.automaticallySwitchDisplay], let mainScreen = NSScreen.main,
                      let mainUUID = mainScreen.displayUUID {
                coordinator.selectedScreenUUID = mainUUID
                selectedScreen = mainScreen
            } else {
                if let window = window {
                    window.alphaValue = 0
                }
                return
            }

            vm.screenUUID = selectedScreen.displayUUID
            vm.notchSize = getClosedNotchSize(screenUUID: selectedScreen.displayUUID)

            if window == nil {
                window = createBoringNotchWindow(for: selectedScreen, with: vm)
            }

            if let window = window {
                positionWindow(window, on: selectedScreen, changeAlpha: changeAlpha)

                if vm.notchState == .closed {
                    vm.close()
                }
            }
        }
    }

    @objc func togglePopover(_ sender: Any?) {
        if window?.isVisible == true {
            window?.orderOut(nil)
        } else {
            window?.orderFrontRegardless()
        }
    }

    @objc func showMenu() {
        statusItem?.menu?.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc func quitAction() {
        NSApplication.shared.terminate(self)
    }
}

extension Notification.Name {
    static let selectedScreenChanged = Notification.Name("SelectedScreenChanged")
    static let notchHeightChanged = Notification.Name("NotchHeightChanged")
    static let showOnAllDisplaysChanged = Notification.Name("showOnAllDisplaysChanged")
    static let automaticallySwitchDisplayChanged = Notification.Name("automaticallySwitchDisplayChanged")
}

extension CGRect: @retroactive Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(origin.x)
        hasher.combine(origin.y)
        hasher.combine(size.width)
        hasher.combine(size.height)
    }

    public static func == (lhs: CGRect, rhs: CGRect) -> Bool {
        return lhs.origin == rhs.origin && lhs.size == rhs.size
    }
}
