//
//  Constants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 10. 17..
//

import SwiftUI
import Defaults

let spacing: CGFloat = 16

extension Defaults.Keys {
    // MARK: Général
    static let menubarIcon = Key<Bool>("menubarIcon", default: true)
    static let showOnAllDisplays = Key<Bool>("showOnAllDisplays", default: false)
    static let automaticallySwitchDisplay = Key<Bool>("automaticallySwitchDisplay", default: true)

    // MARK: Comportement
    static let minimumHoverDuration = Key<TimeInterval>("minimumHoverDuration", default: 0.3)
    static let enableHaptics = Key<Bool>("enableHaptics", default: true)
    static let openNotchOnHover = Key<Bool>("openNotchOnHover", default: true)
    static let notchHeightMode = Key<WindowHeightMode>(
        "notchHeightMode",
        default: WindowHeightMode.matchRealNotchSize
    )
    static let nonNotchHeightMode = Key<WindowHeightMode>(
        "nonNotchHeightMode",
        default: WindowHeightMode.matchMenuBar
    )
    static let nonNotchHeight = Key<CGFloat>("nonNotchHeight", default: 32)
    static let notchHeight = Key<CGFloat>("notchHeight", default: 32)
    static let showOnLockScreen = Key<Bool>("showOnLockScreen", default: false)
    static let hideFromScreenRecording = Key<Bool>("hideFromScreenRecording", default: false)

    // MARK: Modules
    /// Faux : la notch disparaît et tout ce qui vit dedans s'arrête (sessions et hooks, quotas, chat, dépôt).
    /// Captures, enregistreur et outils d'écran restent actifs.
    static let islandEnabled = Key<Bool>("islandEnabled", default: true)
    static let moduleSessions = Key<Bool>("moduleSessions", default: true)
    static let moduleUsage = Key<Bool>("moduleUsage", default: true)
    static let moduleDepot = Key<Bool>("moduleDepot", default: true)
    static let depotRetentionDays = Key<Int>("depotRetentionDays", default: 7)
    static let moduleRecorder = Key<Bool>("moduleRecorder", default: true)
    /// Réglages de l'enregistreur (caméra, micro, dossier), JSON de `RecorderSettings`.
    static let recorderSettingsData = Key<Data?>("recorderSettingsData", default: nil)
    static let moduleCapture = Key<Bool>("moduleCapture", default: true)
    /// Réglages de capture (format, dossier), JSON de `CaptureSettings`.
    static let captureSettingsData = Key<Data?>("captureSettingsData", default: nil)
    static let moduleChat = Key<Bool>("moduleChat", default: true)
    static let moduleScreenTools = Key<Bool>("moduleScreenTools", default: true)
    /// Réglages des outils d'écran, JSON de `ScreenToolsSettings`.
    static let screenToolsSettingsData = Key<Data?>("screenToolsSettingsData", default: nil)

    // MARK: Apparence
    static let enableShadow = Key<Bool>("enableShadow", default: true)
    static let cornerRadiusScaling = Key<Bool>("cornerRadiusScaling", default: true)
    static let hideTitleBar = Key<Bool>("hideTitleBar", default: true)

    // MARK: Gestes
    static let enableGestures = Key<Bool>("enableGestures", default: true)
    static let closeGestureEnabled = Key<Bool>("closeGestureEnabled", default: true)
    static let gestureSensitivity = Key<CGFloat>("gestureSensitivity", default: 200.0)
}
