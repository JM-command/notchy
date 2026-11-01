//
//  SessionsView.swift
//  Notchy
//
//  Onglet Sessions : permissions à traiter en haut, puis les sessions Claude Code ouvertes.
//

import NotchyShared
import SessionCore
import SwiftUI

struct SessionsView: View {
    @ObservedObject private var controller = SessionsController.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if let error = controller.serverError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
                ForEach(controller.pending) { request in
                    PermissionCard(request: request, session: controller.session(id: request.sessionId))
                }
                if controller.sessions.isEmpty && controller.pending.isEmpty {
                    Text("Aucune session Claude Code ouverte")
                        .font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 60)
                } else {
                    ForEach(controller.sessions) { session in
                        SessionRow(session: session, flashing: controller.flashSessionId == session.id)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
    }
}

private struct SessionRow: View {
    let session: Session
    let flashing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(Self.color(session.state)).frame(width: 8, height: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(session.projectName).font(.headline).lineLimit(1)
                    Text(Self.label(session)).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                if let message = session.lastMessage, !message.isEmpty {
                    Text(message).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(flashing ? 0.18 : 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(flashing ? 0.8 : 0), lineWidth: 1))
    }

    static func color(_ state: SessionState) -> Color {
        switch state {
        case .idle: return .gray
        case .working: return .blue
        case .waitingPermission: return .orange
        case .waitingInput: return .green
        }
    }

    static func label(_ session: Session) -> String {
        switch session.state {
        case .idle: return "Au repos"
        case .working: return session.currentTool.map { "Travaille · \($0)" } ?? "Travaille"
        case .waitingPermission: return "Attend une permission"
        case .waitingInput: return "Attend votre réponse"
        }
    }
}

private struct PermissionCard: View {
    let request: PendingPermission
    let session: Session?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "lock.shield.fill").foregroundStyle(.orange)
                Text(session?.projectName ?? "Session").font(.headline).lineLimit(1)
                Text(request.toolName ?? "Outil").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            Text(Self.summary(request.toolInput))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(3)
            HStack {
                Spacer()
                Button("Refuser") { SessionsController.shared.resolve(request, allow: false) }
                    .buttonStyle(.bordered)
                Button("Approuver") { SessionsController.shared.resolve(request, allow: true) }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.6), lineWidth: 1))
    }

    /// Ce que Claude veut faire, en une ligne lisible (commande, fichier, motif...).
    static func summary(_ input: JSONValue?) -> String {
        guard let input else { return "" }
        for key in ["command", "file_path", "path", "url", "pattern", "description"] {
            if let value = input[key]?.stringValue, !value.isEmpty { return value }
        }
        return ""
    }
}
