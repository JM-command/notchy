//
//  RecorderDevices.swift
//  Notchy
//
//  Liste des caméras et micros disponibles (intégrés, externes, Continuity Camera).
//

import AVFoundation
import RecorderCore

public enum RecorderDevices {
    public static func cameras() -> [DeviceInfo] {
        let types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external, .continuityCamera]
        return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified)
            .devices.map { DeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
    }

    public static func microphones() -> [DeviceInfo] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
            .devices.map { DeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
    }
}
