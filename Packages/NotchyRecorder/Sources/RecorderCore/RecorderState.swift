//
//  RecorderState.swift
//  Notchy
//
//  États du recorder et transitions autorisées. Pure, sans dépendance système.
//

import Foundation

public enum RecorderState: Equatable, Sendable {
    case idle
    case preparing
    case recording
    case paused
    case finishing
    case finished(URL)
    case failed(String)

    public var isActive: Bool {
        switch self {
        case .preparing, .recording, .paused, .finishing: return true
        default: return false
        }
    }

    /// Vrai quand une capture tourne ou attend (le minuteur est affiché).
    public var showsTimer: Bool { self == .recording || self == .paused }
}

public enum RecorderEvent: Equatable, Sendable {
    case start
    case started
    case pause
    case resume
    case stop
    case finished(URL)
    case failed(String)
    case dismiss
}

public enum RecorderTransition {
    /// Renvoie le nouvel état, ou nil si la transition est refusée.
    public static func next(from state: RecorderState, on event: RecorderEvent) -> RecorderState? {
        switch (state, event) {
        case (.idle, .start), (.finished, .start), (.failed, .start): return .preparing
        case (.preparing, .started): return .recording
        case (.recording, .pause): return .paused
        case (.paused, .resume): return .recording
        case (.recording, .stop), (.paused, .stop): return .finishing
        case (.preparing, .stop): return .idle
        case (.finishing, .finished(let url)): return .finished(url)
        case (.preparing, .failed(let message)), (.recording, .failed(let message)),
             (.paused, .failed(let message)), (.finishing, .failed(let message)):
            return .failed(message)
        case (.finished, .dismiss), (.failed, .dismiss): return .idle
        default: return nil
        }
    }
}
