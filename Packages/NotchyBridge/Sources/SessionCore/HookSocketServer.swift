import Foundation
import Darwin
import NotchyShared

/// Serveur de socket Unix : reçoit les `Envelope` des bridges, alimente le `SessionStore`,
/// et pour une PermissionRequest garde la connexion ouverte jusqu'à la décision.
public final class HookSocketServer: @unchecked Sendable {
    public let socketPath: String
    public let store: SessionStore
    /// Délai max avant de laisser Claude Code retomber sur son invite normale.
    /// Doit rester inférieur au `timeout` du hook dans settings.json.
    public var permissionTimeout: TimeInterval

    private let lock = NSLock()
    private var listenFd: Int32 = -1
    private var running = false
    private let loopDone = DispatchSemaphore(value: 0)
    private let queue = DispatchQueue(label: "notchy.hook.connections", attributes: .concurrent)

    public init(socketPath: String = NotchyPaths.socketPath(), store: SessionStore, permissionTimeout: TimeInterval = 110) {
        self.socketPath = socketPath
        self.store = store
        self.permissionTimeout = permissionTimeout
    }

    public func start() throws {
        lock.lock(); defer { lock.unlock() }
        guard !running else { return }
        listenFd = try UnixSocket.listen(path: socketPath)
        running = true
        let fd = listenFd
        Thread.detachNewThread { [weak self] in
            self?.acceptLoop(fd)
            self?.loopDone.signal()
        }
    }

    /// Idempotent. Annule les permissions en attente : leurs bridges voient un EOF et se retirent.
    public func stop() {
        lock.lock()
        guard running else { lock.unlock(); return }
        running = false
        let fd = listenFd
        lock.unlock()
        _ = loopDone.wait(timeout: .now() + 2)
        close(fd)
        unlink(socketPath)
        store.cancelAll()
    }

    private var isRunning: Bool { lock.lock(); defer { lock.unlock() }; return running }

    private func acceptLoop(_ fd: Int32) {
        while isRunning {
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&p, 1, 200) > 0 else { continue }
            let client = accept(fd, nil, nil)
            guard client >= 0 else { continue }
            var one: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
            queue.async { [weak self] in self?.handle(client) }
        }
    }

    private func handle(_ fd: Int32) {
        defer { close(fd) }
        guard UnixSocket.peerIsSameUser(fd),
              let line = try? UnixSocket.readLine(fd, maxBytes: 8 << 20, timeout: 2),
              let envelope = try? NotchyCodec.decode(Envelope.self, from: line)
        else { return }

        let payload = envelope.hook
        let provider = envelope.provider
        // Le bridge peut mentir sur expectsResponse : on revalide l'événement côté serveur.
        guard envelope.expectsResponse, Envelope.needsResponse(payload, provider: provider) else {
            store.apply(payload, hookParentPid: envelope.hookParentPid, provider: provider)
            return
        }

        if payload.event == .preToolUse {
            handleQuestion(fd, payload, envelope)
            return
        }

        let ticket = store.beginPermission(payload, hookParentPid: envelope.hookParentPid, provider: provider)
        // Si le bridge disparaît (Claude a été tué, ou l'utilisateur a répondu dans le terminal), on annule.
        let outcome = ticket.wait(timeout: permissionTimeout) { UnixSocket.peerClosed(fd) }
        switch outcome {
        case .decided(let decision):
            if let data = try? NotchyCodec.encodeLine(Response(decision: decision)) {
                try? UnixSocket.writeAll(fd, data)
            }
        case .cancelled:
            store.cancel(requestId: ticket.id)  // sans effet si déjà annulée
        }
    }

    private func handleQuestion(_ fd: Int32, _ payload: HookPayload, _ envelope: Envelope) {
        // Questions illisibles : on traite l'événement comme un PreToolUse ordinaire, le bridge ne répond rien.
        guard let ticket = store.beginQuestion(payload, hookParentPid: envelope.hookParentPid, provider: envelope.provider) else {
            store.apply(payload, hookParentPid: envelope.hookParentPid, provider: envelope.provider)
            return
        }
        switch ticket.wait(timeout: permissionTimeout, isAborted: { UnixSocket.peerClosed(fd) }) {
        case .answered(let answers):
            if let data = try? NotchyCodec.encodeLine(Response(decision: nil, answers: answers)) {
                try? UnixSocket.writeAll(fd, data)
            }
        case .cancelled:
            store.cancelQuestion(questionId: ticket.id)
        }
    }
}
