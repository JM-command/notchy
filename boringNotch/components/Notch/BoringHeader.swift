//
//  BoringHeader.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import Defaults
import NotchyCat
import SwiftUI

struct BoringHeader: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var recording = RecordingMode.shared
    @Default(.moduleChat) private var chatEnabled
    @Default(.moduleCapture) private var captureEnabled
    var body: some View {
        HStack(spacing: 0) {
            HStack {
                TabSelectionView()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(vm.notchState == .closed ? 0 : 1)
            .blur(radius: vm.notchState == .closed ? 20 : 0)
            .zIndex(2)

            if vm.notchState == .open {
                Rectangle()
                    .fill(NSScreen.screen(withUUID: coordinator.selectedScreenUUID)?.safeAreaInsets.top ?? 0 > 0 ? .black : .clear)
                    .frame(width: vm.closedNotchSize.width)
                    .mask {
                        NotchShape()
                    }
            }

            HStack(spacing: 4) {
                if vm.notchState == .open {
                    if captureEnabled {
                        let selected = coordinator.currentView == .capture
                        Button {
                            withAnimation(.smooth) { coordinator.currentView = .capture }
                        } label: {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(selected ? .white : .gray)
                                .frame(width: 30, height: 26)
                                .background(Capsule().fill(selected ? Color(nsColor: .secondarySystemFill) : .clear))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("Capture")
                    }
                    if chatEnabled {
                        let chatSelected = coordinator.currentView == .chat
                        Button {
                            withAnimation(.smooth) { coordinator.currentView = .chat }
                        } label: {
                            CatView(animator: CatController.shared.animator, height: 18)
                                .padding(.horizontal, 8)
                                .frame(height: 26)
                                .background(Capsule().fill(chatSelected ? Color(nsColor: .secondarySystemFill) : .clear))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .padding(.trailing, 2)
                    }
                    if recording.isOn { RecordingDot().padding(.trailing, 6) }
                    Button(action: {
                        DispatchQueue.main.async {
                            SettingsWindowController.shared.showWindow()
                        }
                    }) {
                        Capsule()
                            .fill(.black)
                            .frame(width: 30, height: 30)
                            .overlay {
                                Image(systemName: "gear")
                                    .foregroundColor(.white)
                                    .padding()
                                    .imageScale(.medium)
                            }
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .font(.system(.headline, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .opacity(vm.notchState == .closed ? 0 : 1)
            .blur(radius: vm.notchState == .closed ? 20 : 0)
            .zIndex(2)
        }
        .foregroundColor(.gray)
        .environmentObject(vm)
    }
}
