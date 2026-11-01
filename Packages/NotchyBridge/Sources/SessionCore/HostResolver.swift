import Darwin
import Foundation

/// Infos minimales d'un process, suffisantes pour remonter la chaîne des parents.
public struct ProcessInfoLite: Equatable, Sendable {
    public var pid: Int32
    public var parentPid: Int32
    /// Périphérique du terminal de contrôle (ex. `/dev/ttys003`), nil sans TTY.
    public var ttyPath: String?

    public init(pid: Int32, parentPid: Int32, ttyPath: String? = nil) {
        self.pid = pid
        self.parentPid = parentPid
        self.ttyPath = ttyPath
    }
}

public protocol ProcessTable: Sendable {
    func info(pid: Int32) -> ProcessInfoLite?
}

/// Application graphique qui héberge la session (terminal, éditeur, app Claude...).
public struct SessionHost: Equatable, Sendable {
    public var appPid: Int32
    public var bundleId: String?
    /// TTY du process de l'agent, pour sélectionner l'onglet exact (Terminal, iTerm2).
    public var ttyPath: String?
}

public enum HostResolver {
    /// Remonte depuis `pid` (le process claude/codex) jusqu'à la première app graphique.
    /// `appInfo` renvoie `(bundleId)` si le pid est une app GUI normale, nil sinon.
    /// Renvoie nil si aucune app n'est trouvée (session lancée par ssh, tmux détaché, process mort...).
    public static func resolve(pid: Int32, table: ProcessTable,
                               appInfo: (Int32) -> String??, maxDepth: Int = 40) -> SessionHost? {
        var tty: String?
        var current = pid
        var seen = Set<Int32>()
        for _ in 0..<maxDepth {
            guard current > 1, seen.insert(current).inserted, let info = table.info(pid: current) else { return nil }
            if tty == nil { tty = info.ttyPath }
            if case .some(let bundle) = appInfo(current) {
                return SessionHost(appPid: current, bundleId: bundle, ttyPath: tty)
            }
            current = info.parentPid
        }
        return nil
    }
}

/// Table réelle via sysctl.
public struct SystemProcessTable: ProcessTable {
    public init() {}

    public func info(pid: Int32) -> ProcessInfoLite? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var kp = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, UInt32(mib.count), &kp, &size, nil, 0) == 0, size > 0, kp.kp_proc.p_pid == pid else { return nil }
        var tty: String?
        let dev = kp.kp_eproc.e_tdev
        if dev != UInt32.max, dev != 0, let name = devname(dev_t(dev), S_IFCHR) {
            tty = "/dev/" + String(cString: name)
        }
        return ProcessInfoLite(pid: pid, parentPid: kp.kp_eproc.e_ppid, ttyPath: tty)
    }
}
