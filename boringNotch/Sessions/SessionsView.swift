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
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(Self.color(session.state)).frame(width: 8, height: 8).padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(Self.title(session)).font(.headline).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    ProviderBadge(provider: session.provider)
                }
                Text("\(session.projectName) · \(Self.label(session))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if session.provider == .codex, session.state == .waitingInput {
                    Text("Codex attend une réponse : à donner dans son terminal.")
                        .font(.caption).foregroundStyle(.orange)
                }
                // Les notifications (« Claude needs your permission ») doublent le statut : on ne les affiche pas.
                if let message = session.lastMessage, !message.isEmpty, !session.lastMessageIsNotification {
                    Text(message).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(flashing ? 0.18 : (hovering ? 0.13 : 0.07))))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(flashing ? 0.8 : 0), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onHover { inside in
            hovering = inside
            if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .onTapGesture { SessionsController.shared.focus(session) }
        .help("Ouvrir le terminal de cette session")
    }

    static func color(_ state: SessionState) -> Color {
        switch state {
        case .idle: return .gray
        case .working: return .blue
        case .waitingPermission: return .orange
        case .waitingInput: return .green
        }
    }

    /// Titre concret : ta dernière demande à cette session, sinon le dossier.
    static func title(_ session: Session) -> String {
        let prompt = (session.lastUserPrompt ?? "")
            .components(separatedBy: .newlines).first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return prompt.isEmpty ? session.projectName : prompt
    }

    static func label(_ session: Session) -> String {
        switch session.state {
        case .idle: return "Au repos"
        case .working:
            guard let tool = session.currentTool else { return "Travaille" }
            return "Travaille · " + PermissionCard.title(tool).replacingOccurrences(of: "Veut ", with: "")
        case .waitingPermission: return "Attend ta permission"
        case .waitingInput: return "Attend ta réponse"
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
                Text(Self.title(request.toolName)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            let summary = Self.summary(request.toolInput)
            if !summary.isEmpty {
                Text(summary)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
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

    /// Libellé lisible de l'outil : « Bash » -> « Veut lancer une commande », outils MCP raccourcis.
    static func title(_ tool: String?) -> String {
        guard let tool, !tool.isEmpty else { return "Demande une permission" }
        switch tool {
        case "Bash": return "Veut lancer une commande"
        case "Edit", "MultiEdit": return "Veut modifier un fichier"
        case "Write": return "Veut écrire un fichier"
        case "Read": return "Veut lire un fichier"
        case "WebFetch": return "Veut ouvrir une page web"
        case "WebSearch": return "Veut chercher sur le web"
        default:
            // mcp__serveur__outil -> « serveur · outil »
            let parts = tool.components(separatedBy: "__").filter { !$0.isEmpty }
            if parts.first == "mcp", parts.count >= 3 { return "\(parts[1]) · \(parts.dropFirst(2).joined(separator: " "))" }
            return tool
        }
    }

    /// Ce que Claude veut faire, en une ligne lisible (commande, fichier, motif...).
    static func summary(_ input: JSONValue?) -> String {
        guard let input else { return "" }
        for key in ["command", "file_path", "path", "url", "query", "pattern", "prompt", "description"] {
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

/// Question interactive (AskUserQuestion) : une question à la fois (Retour / Suivant, Envoyer à la fin),
/// hauteur fixe `QuestionCard.height` (reprise par le calcul de hauteur de la notch).
struct QuestionCard: View {
    static let height: CGFloat = 280

    let question: PendingQuestion
    let session: Session?
    @State private var step = 0
    @State private var selection: [String: Set<String>] = [:]

    private var items: [QuestionItem] { question.questions }
    private var current: QuestionItem { items[min(step, items.count - 1)] }
    private var isLast: Bool { step >= items.count - 1 }
    private var allAnswered: Bool { items.allSatisfy { !(selection[$0.question] ?? []).isEmpty } }
    private var currentAnswered: Bool { !(selection[current.question] ?? []).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(session?.projectName ?? "Session").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                ProviderBadge(provider: question.provider)
                if let header = current.header, !header.isEmpty {
                    Text(header).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if items.count > 1 {
                    Text("\(step + 1)/\(items.count)").font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Text(current.question)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading)
                .help(current.question)
            VStack(spacing: 4) {
                ForEach(Array(current.options.enumerated()), id: \.element.label) { index, option in
                    optionRow(current, option, index: index)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 156, alignment: .top)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Button("Répondre au terminal") { SessionsController.shared.dismiss(question) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
                if step > 0 {
                    Button("Retour") { step -= 1 }.buttonStyle(.bordered)
                }
                if isLast {
                    Button("Envoyer") { send() }
                        .buttonStyle(.plain).modifier(PrimaryPill(enabled: allAnswered))
                        .disabled(!allAnswered)
                } else {
                    Button("Suivant") { step += 1 }
                        .buttonStyle(.plain).modifier(PrimaryPill(enabled: currentAnswered))
                        .disabled(!currentAnswered)
                }
            }
            .font(.system(size: 11))
            .controlSize(.small)
        }
        .padding(10)
        .frame(height: Self.height)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func optionRow(_ item: QuestionItem, _ option: QuestionOption, index: Int) -> some View {
        let chosen = selection[item.question]?.contains(option.label) ?? false
        let desc = option.description ?? ""
        return Button { toggle(item, option.label) } label: {
            HStack(alignment: .top, spacing: 8) {
                Text("\(index + 1)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(chosen ? Color.black : Color.secondary)
                    .frame(width: 16, height: 16)
                    .background(RoundedRectangle(cornerRadius: 4).fill(chosen ? Color.white : Color.white.opacity(0.12)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.label).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    if !desc.isEmpty {
                        Text(desc).font(.system(size: 10)).foregroundStyle(.secondary)
                            .lineLimit(item.options.count > 3 ? 1 : 2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                if chosen { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(chosen ? 0.16 : 0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(desc.isEmpty ? option.label : "\(option.label)\n\(desc)")
        .keyboardShortcut(index < 9 ? KeyEquivalent(Character("\(index + 1)")) : KeyEquivalent("9"), modifiers: [])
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
        for item in items {
            // Ordre des options conservé pour les réponses multiples.
            let picked = item.options.map(\.label).filter { selection[item.question]?.contains($0) ?? false }
            answers[item.question] = picked.joined(separator: ", ")
        }
        SessionsController.shared.answer(question, answers: answers)
    }
}

/// Bouton principal : pastille blanche active, gris lisible (texte clair sur fond gris) quand désactivé.
private struct PrimaryPill: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        content
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(enabled ? Color.black : Color.white.opacity(0.6))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(enabled ? Color.white : Color.white.opacity(0.18)))
    }
}
