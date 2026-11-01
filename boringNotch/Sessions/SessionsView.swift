//
//  SessionsView.swift
//  Notchy
//
//  Onglet Sessions : permissions et questions à traiter en haut, puis les sessions Claude Code et Codex ouvertes.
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
                ForEach(controller.questions) { question in
                    QuestionCard(question: question, session: controller.session(id: question.sessionId))
                }
                ForEach(controller.pending) { request in
                    PermissionCard(request: request, session: controller.session(id: request.sessionId))
                }
                if controller.sessions.isEmpty && controller.pending.isEmpty && controller.questions.isEmpty {
                    Text("0 session")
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
                    ProviderBadge(provider: session.provider)
                    Text(Self.label(session)).font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                if session.provider == .codex, session.state == .waitingInput {
                    Text("Codex attend une réponse : à donner dans son terminal.")
                        .font(.caption).foregroundStyle(.orange)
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
                ProviderBadge(provider: request.provider)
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

private struct ProviderBadge: View {
    let provider: AgentProvider

    var body: some View {
        Text(provider.displayName)
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Capsule().fill((provider == .codex ? Color.teal : Color.orange).opacity(0.28)))
            .foregroundStyle(provider == .codex ? Color.teal : Color.orange)
    }
}

/// Question interactive (AskUserQuestion) : une option par question (plusieurs si multiSelect), puis envoi.
private struct QuestionCard: View {
    let question: PendingQuestion
    let session: Session?
    @State private var selection: [String: Set<String>] = [:]

    private var complete: Bool {
        question.questions.allSatisfy { !(selection[$0.question] ?? []).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "questionmark.bubble.fill").foregroundStyle(.blue)
                Text(session?.projectName ?? "Session").font(.headline).lineLimit(1)
                ProviderBadge(provider: question.provider)
                Spacer(minLength: 0)
            }
            ForEach(question.questions, id: \.question) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.question).font(.callout).lineLimit(3)
                    ForEach(item.options, id: \.label) { option in
                        optionRow(item, option)
                    }
                }
            }
            HStack {
                Button("Répondre au terminal") { SessionsController.shared.dismiss(question) }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Envoyer") { send() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!complete)
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.blue.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.blue.opacity(0.6), lineWidth: 1))
    }

    private func optionRow(_ item: QuestionItem, _ option: QuestionOption) -> some View {
        let chosen = selection[item.question]?.contains(option.label) ?? false
        return Button { toggle(item, option.label) } label: {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: chosen ? (item.multiSelect ? "checkmark.square.fill" : "largecircle.fill.circle")
                                          : (item.multiSelect ? "square" : "circle"))
                VStack(alignment: .leading, spacing: 0) {
                    Text(option.label).font(.caption.weight(.semibold))
                    if let d = option.description, !d.isEmpty {
                        Text(d).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(chosen ? 0.18 : 0.07)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ item: QuestionItem, _ label: String) {
        var set = selection[item.question] ?? []
        if item.multiSelect {
            if set.contains(label) { set.remove(label) } else { set.insert(label) }
        } else {
            set = [label]
        }
        selection[item.question] = set
    }

    private func send() {
        var answers: [String: String] = [:]
        for item in question.questions {
            // Ordre des options conservé pour les réponses multiples.
            let picked = item.options.map(\.label).filter { selection[item.question]?.contains($0) ?? false }
            answers[item.question] = picked.joined(separator: ", ")
        }
        SessionsController.shared.answer(question, answers: answers)
    }
}
