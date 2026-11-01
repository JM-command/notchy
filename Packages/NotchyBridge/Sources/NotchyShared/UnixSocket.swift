import Foundation
import Darwin

public enum SocketError: Error, Equatable {
    case pathTooLong
    case insecureDirectory(String)
    case alreadyRunning
    case connectFailed(Int32)
    case timeout
    case lineTooLong
    case system(String, Int32)
}

/// Fine couche POSIX sur les sockets Unix (flux). Bloquant, avec timeouts via poll().
public enum UnixSocket {
    static func address(for path: String) throws -> sockaddr_un {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8)
        let cap = MemoryLayout.size(ofValue: addr.sun_path)
        guard bytes.count < cap else { throw SocketError.pathTooLong }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        return addr
    }

    private static func makeSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw SocketError.system("socket", errno) }
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    private static func connectCall(_ fd: Int32, _ addr: inout sockaddr_un) -> Int32 {
        withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }

    /// Connexion client avec timeout. Le fd rendu est bloquant, avec un timeout d'écriture de 2 s.
    public static func connect(path: String, timeout: TimeInterval) throws -> Int32 {
        var addr = try address(for: path)
        let fd = try makeSocket()
        let flags = fcntl(fd, F_GETFL)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        if connectCall(fd, &addr) != 0 {
            let e = errno
            guard e == EINPROGRESS else { close(fd); throw SocketError.connectFailed(e) }
            var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let n = poll(&p, 1, Int32(max(0, timeout) * 1000))
            if n <= 0 { close(fd); throw SocketError.timeout }
            var err: Int32 = 0
            var len = socklen_t(MemoryLayout<Int32>.size)
            getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len)
            if err != 0 { close(fd); throw SocketError.connectFailed(err) }
        }
        _ = fcntl(fd, F_SETFL, flags)
        var tv = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        return fd
    }

    /// Crée le socket d'écoute en 0600 dans un dossier appartenant à l'utilisateur et fermé aux autres.
    public static func listen(path: String, backlog: Int32 = 16) throws -> Int32 {
        var addr = try address(for: path)
        try prepareDirectory((path as NSString).deletingLastPathComponent)

        if FileManager.default.fileExists(atPath: path) {
            if let probe = try? connect(path: path, timeout: 0.3) {
                close(probe)
                throw SocketError.alreadyRunning
            }
            unlink(path)  // socket périmé d'un crash précédent
        }

        let fd = try makeSocket()
        let oldMask = umask(0o177)
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        let bindErr = errno
        umask(oldMask)
        guard rc == 0 else { close(fd); throw SocketError.system("bind", bindErr) }
        chmod(path, 0o600)
        guard Darwin.listen(fd, backlog) == 0 else {
            let e = errno
            close(fd)
            unlink(path)
            throw SocketError.system("listen", e)
        }
        return fd
    }

    /// Crée le dossier en 0700 s'il n'existe pas. S'il existe déjà, il doit être à nous
    /// et non accessible en écriture aux autres : on ne change jamais les droits d'un dossier existant.
    static func prepareDirectory(_ dir: String) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: dir) {
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            return
        }
        var st = stat()
        guard stat(dir, &st) == 0 else { throw SocketError.system("stat", errno) }
        if st.st_uid != getuid() || (st.st_mode & 0o022) != 0 {
            throw SocketError.insecureDirectory(dir)
        }
    }

    public static func peerIsSameUser(_ fd: Int32) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == getuid()
    }

    /// Le pair a fermé sa fin (EOF) sans qu'on lui ait demandé quoi que ce soit.
    public static func peerClosed(_ fd: Int32) -> Bool {
        var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard poll(&p, 1, 0) > 0 else { return false }
        if p.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { return true }
        var b: UInt8 = 0
        return recv(fd, &b, 1, MSG_PEEK | MSG_DONTWAIT) == 0
    }

    public static func writeAll(_ fd: Int32, _ data: Data) throws {
        try data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) in
            var off = 0
            while off < buf.count {
                let n = write(fd, buf.baseAddress! + off, buf.count - off)
                if n < 0 {
                    if errno == EINTR { continue }
                    throw SocketError.system("write", errno)
                }
                off += n
            }
        }
    }

    /// Lit jusqu'au prochain \n (exclu). `nil` si EOF sans aucune donnée. Lève `.timeout` si rien n'arrive.
    public static func readLine(_ fd: Int32, maxBytes: Int, timeout: TimeInterval) throws -> Data? {
        let deadline = Date().addingTimeInterval(timeout)
        var out = Data()
        var chunk = [UInt8](repeating: 0, count: 8192)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 { throw SocketError.timeout }
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let r = poll(&p, 1, Int32(min(remaining * 1000, Double(Int32.max)).rounded(.up)))
            if r < 0 { if errno == EINTR { continue }; throw SocketError.system("poll", errno) }
            if r == 0 { continue }
            let n = read(fd, &chunk, chunk.count)
            if n < 0 { if errno == EINTR { continue }; throw SocketError.system("read", errno) }
            if n == 0 { return out.isEmpty ? nil : out }
            if let nl = chunk[0..<n].firstIndex(of: 0x0A) {
                out.append(contentsOf: chunk[0..<nl])
                return out
            }
            out.append(contentsOf: chunk[0..<n])
            if out.count > maxBytes { throw SocketError.lineTooLong }
        }
    }
}
