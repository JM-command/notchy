//
//  ContentView.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import Combine
import Defaults
import NotchyCat
import NotchyShared
import SwiftUI

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: BoringViewModel

    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var sessions = SessionsController.shared
    @ObservedObject var recording = RecordingMode.shared
    @Default(.moduleSessions) private var sessionsEnabled
    @Default(.moduleUsage) private var usageEnabled
    @Default(.moduleChat) private var chatEnabled
    @Default(.moduleDepot) private var depotEnabled
    @ObservedObject var depot = DepotController.shared
    @ObservedObject var recorder = RecorderModule.shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false

    @State private var gestureProgress: CGFloat = .zero

    @State private var haptics: Bool = false

    // Shared interactive spring for movement/resizing to avoid conflicting animations
    private let animationSpring = Animation.interactiveSpring(response: 0.38, dampingFraction: 0.8, blendDuration: 0)

    private var topCornerRadius: CGFloat {
       ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.top
                : cornerRadiusInsets.closed.top
    }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: ((vm.notchState == .open) && Defaults[.cornerRadiusScaling])
                ? cornerRadiusInsets.opened.bottom
                : cornerRadiusInsets.closed.bottom
        )
    }

    var body: some View {
        let gestureScale: CGFloat = {
            guard gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.01
            return max(0.6, scaleFactor)
        }()

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                let mainLayout = NotchLayout()
                    .frame(width: vm.notchState == .open ? openNotchSize.width - 62 : nil, alignment: .top)
                    .padding(
                        .horizontal,
                        vm.notchState == .open
                        ? Defaults[.cornerRadiusScaling]
                        ? (cornerRadiusInsets.opened.top) : (cornerRadiusInsets.opened.bottom)
                        : closedEdgePadding
                    )
                    .padding([.horizontal, .bottom], vm.notchState == .open ? 12 : 0)
                    .background(.black)
                    .clipShape(currentNotchShape)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.black)
                            .frame(height: 1)
                            .padding(.horizontal, topCornerRadius)
                    }
                    .shadow(
                        color: ((vm.notchState == .open || isHovering) && Defaults[.enableShadow])
                            ? .black.opacity(0.7) : .clear, radius: Defaults[.cornerRadiusScaling] ? 6 : 4
                    )
                    .padding(
                        .bottom,
                        vm.effectiveClosedNotchHeight == 0 ? 10 : 0
                    )

                mainLayout
                    .frame(height: vm.notchState == .open ? vm.notchSize.height : nil)
                    .conditionalModifier(true) { view in
                        let openAnimation = Animation.spring(response: 0.42, dampingFraction: 0.8, blendDuration: 0)
                        let closeAnimation = Animation.spring(response: 0.45, dampingFraction: 1.0, blendDuration: 0)

                        return view
                            .animation(vm.notchState == .open ? openAnimation : closeAnimation, value: vm.notchState)
                            .animation(.smooth, value: gestureProgress)
                            .animation(.smooth(duration: 0.3), value: vm.notchSize.height)
                    }
                    .contentShape(Rectangle())
                    .conditionalModifier(depotEnabled) { view in
                        view.onDrop(of: [.fileURL, .image, .url, .utf8PlainText, .plainText],
                                    isTargeted: $depot.isTargeted) { providers in
                            handleDepotDrop(providers)
                        }
                    }
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        doOpen()
                    }
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                    }
                    .conditionalModifier(Defaults[.closeGestureEnabled] && Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .up) { translation, phase in
                                handleUpGesture(translation: translation, phase: phase)
                            }
                    }
                    .onAppear { CatController.shared.setShown(true, notch: vm) }
                    .onDisappear { CatController.shared.setShown(false, notch: vm) }
                    .onChange(of: sessions.pending.count) { _, _ in vm.refreshOpenHeight() }
                    .onChange(of: sessions.questions.count) { _, _ in vm.refreshOpenHeight() }
                    .onChange(of: sessions.sessions.count) { _, _ in vm.refreshOpenHeight() }
                    .onChange(of: coordinator.currentView) { _, _ in vm.refreshOpenHeight() }
                    .onChange(of: vm.notchState) { _, newState in
                        if newState == .closed && isHovering {
                            withAnimation {
                                isHovering = false
                            }
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Réglages") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                    }
                if vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: vm.closedNotchSize.width, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        .compositingGroup()
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: .top
        )
        .animation(.smooth, value: gestureProgress)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                if vm.notchState == .open {
                    BoringHeader()
                        .frame(height: max(24, vm.effectiveClosedNotchHeight))
                        .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
                } else {
                    HStack(spacing: 0) {
                        HStack(spacing: 2) {
                            if sessionsEnabled, let provider = sessions.flashProvider {
                                FinishedAgentBadge(provider: provider)
                                    .transition(.scale.combined(with: .opacity))
                            }
                            if chatEnabled {
                                CatView(animator: CatController.shared.animator, height: 16)
                            }
                        }
                        .frame(width: closedWingWidth, height: vm.effectiveClosedNotchHeight, alignment: .trailing)
                        Rectangle().fill(.clear).frame(width: closedCenterWidth, height: vm.effectiveClosedNotchHeight)
                        Group {
                            if recording.isOn {
                                RecordingDot()
                            } else if recorder.state.showsTimer {
                                RecorderTimerBadge()
                            } else if usageEnabled {
                                ClosedQuotaRing().frame(width: 20, height: 20)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: closedWingWidth, height: vm.effectiveClosedNotchHeight, alignment: .leading)
                    }
                    .animation(.smooth(duration: 0.25), value: closedWingWidth)
                }
            }
            .zIndex(2)
            if vm.notchState == .open {
                VStack {
                    let tabsOn = enabledTabs().map(\.view)
                    if tabsOn.isEmpty {
                        Text("Aucun module actif. Réglages : Modules.")
                            .font(.callout).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        switch tabsOn.contains(coordinator.currentView) ? coordinator.currentView : tabsOn[0] {
                        case .sessions:
                            SessionsView()
                        case .usage:
                            UsageView()
                        case .depot:
                            DepotView()
                        case .recorder:
                            RecorderView()
                        case .capture:
                            CaptureView()
                        case .chat:
                            ChatView()
                        }
                    }
                }
                .transition(
                    .scale(scale: 0.8, anchor: .top)
                    .combined(with: .opacity)
                    .animation(.smooth(duration: 0.35))
                )
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity(gestureProgress != 0 ? 1.0 - min(abs(gestureProgress) * 0.1, 0.3) : 1.0)
            }
        }
    }

    /// Largeur du centre de la barre fermée. Avec une vraie encoche, les côtés démarrent 6 pt hors de l'encoche matérielle.
    private var closedCenterWidth: CGFloat {
        let screen = vm.screenUUID.flatMap { NSScreen.screen(withUUID: $0) } ?? NSScreen.main
        let hasNotch = (screen?.safeAreaInsets.top ?? 0) > 0
        return hasNotch ? vm.closedNotchSize.width + 12 : vm.closedNotchSize.width - 20
    }

    /// Dépôt d'un élément sur la notch (fermée ou ouverte) : copie, puis ouverture sur l'onglet Dépôt.
    private func handleDepotDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !depot.isDraggingOut else { return false }
        depot.ingest(providers)
        coordinator.currentView = .depot
        if vm.notchState == .closed { doOpen() }
        return true
    }

    /// Marge entre le contenu de la barre fermée et son bord extérieur.
    private let closedEdgePadding: CGFloat = 8

    /// Largeur de chaque aile de la barre fermée : le contenu réel du côté le plus chargé, ailes symétriques pour rester centrées sur l'encoche.
    private var closedWingWidth: CGFloat {
        let catWidth = 16 * CGFloat(CatSprites.gridWidth) / CGFloat(CatSprites.gridHeight)
        var left: CGFloat = chatEnabled ? catWidth + 4 : 0
        if sessionsEnabled, sessions.flashProvider != nil { left += 16 }
        let right: CGFloat = recording.isOn ? 12 : recorder.state.showsTimer ? 48 : usageEnabled ? 28 : 0
        return max(left, right, 12)
    }

    private func doOpen() {
        withAnimation(animationSpring) {
            vm.open()
        }
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        hoverTask?.cancel()

        if hovering {
            withAnimation(animationSpring) {
                isHovering = true
            }

            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }

            guard vm.notchState == .closed,
                  Defaults[.openNotchOnHover] else { return }

            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering else { return }

                    self.doOpen()
                }
            }
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }

                    // Une demande en attente reste dans l'onglet Sessions : la notch se ferme quand même,
                    // pour ne pas masquer l'écran (elle se rouvre à la prochaine demande).
                    // Pendant une sélection de capture, l'overlay passe sous le pointeur : la notch reste ouverte pour pouvoir être capturée.
                    if self.vm.notchState == .open && !CaptureModule.shared.isSelecting {
                        self.vm.close()
                    }
                }
            }
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }

        if phase == .ended {
            withAnimation(animationSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open else { return }

        withAnimation(animationSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * -20
        }

        if phase == .ended {
            withAnimation(animationSpring) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(animationSpring) {
                isHovering = false
            }
            gestureProgress = .zero
            vm.close()

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}

/// Petit point rouge : confirme que le mode enregistrement est actif (invisible dans la capture).
struct RecordingDot: View {
    var body: some View {
        Circle().fill(Color.red).frame(width: 7, height: 7)
            .shadow(color: .red.opacity(0.7), radius: 3)
            .help("Mode enregistrement actif")
    }
}

/// Mini icône de l'agent qui vient de finir, avec une pastille verte de fin.
private struct FinishedAgentBadge: View {
    let provider: AgentProvider

    var body: some View {
        Image("brand-\(provider.rawValue)")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: 14, height: 14)
            .overlay(alignment: .bottomTrailing) {
                Circle().fill(.green).frame(width: 6, height: 6)
                    .overlay(Circle().stroke(.black, lineWidth: 1))
                    .offset(x: 2, y: 2)
            }
    }
}
