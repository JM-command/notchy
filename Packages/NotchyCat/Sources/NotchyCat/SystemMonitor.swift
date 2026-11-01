import Darwin
import Foundation

/// Pression mémoire du système (sysctl `kern.memorystatus_vm_pressure_level`).
public enum MemoryPressure: Int, Equatable {
    case normal = 1, warning = 2, critical = 4

    public init(level: Int) {
        switch level {
        case 4...: self = .critical
        case 2...: self = .warning
        default: self = .normal
        }
    }
}

public struct ProcessStat: Identifiable, Equatable {
    public var pid: Int32
    public var name: String
    /// Pourcentage d'un cœur (peut dépasser 100 sur un processus multi-thread).
    public var cpu: Double
    public var memoryBytes: UInt64
    public var id: Int32 { pid }
}

public struct SystemSnapshot: Equatable {
    /// Charge globale 0...1.
    public var totalLoad: Double
    /// Charge de chaque cœur, 0...1.
    public var coreLoads: [Double]
    public var memoryUsed: UInt64
    public var memoryTotal: UInt64
    public var pressure: MemoryPressure
    public var processes: [ProcessStat]

    public var memoryFree: UInt64 { memoryTotal > memoryUsed ? memoryTotal - memoryUsed : 0 }
}

/// Relevé « moniteur d'activité » avec des API publiques et sans privilège : host_processor_info,
/// host_statistics64, sysctl et libproc. Un relevé complet coûte quelques millisecondes.
/// Non thread-safe : à utiliser depuis une seule file.
public final class SystemMonitor {
    private var previousCores: [CPUTicks]?
    private var previousProcs: [Int32: UInt64] = [:]
    private var previousTime: UInt64?
    private let processLimit: Int
    private let timebase: mach_timebase_info_data_t

    public init(processLimit: Int = 8) {
        self.processLimit = processLimit
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        timebase = tb
    }

    /// Repart d'une base neuve (après une pause).
    public func reset() {
        previousCores = Self.readCoreTicks()
        previousProcs = readProcessTimes().times
        previousTime = DispatchTime.now().uptimeNanoseconds
    }

    /// nil au premier appel : il faut deux relevés pour calculer une charge.
    public func sample() -> SystemSnapshot? {
        let cores = Self.readCoreTicks()
        let procs = readProcessTimes()
        let now = DispatchTime.now().uptimeNanoseconds
        defer { previousCores = cores; previousProcs = procs.times; previousTime = now }
        guard let cores, let oldCores = previousCores, oldCores.count == cores.count, let before = previousTime, now > before else { return nil }

        let loads = zip(oldCores, cores).map { CPUTicks.load(from: $0, to: $1) ?? 0 }
        let total = CPUTicks.load(from: Self.sum(oldCores), to: Self.sum(cores)) ?? 0

        let wall = Double(now - before)
        var stats: [ProcessStat] = []
        for (pid, cpuNs) in procs.times {
            guard let old = previousProcs[pid], cpuNs >= old else { continue }
            let pct = Double(cpuNs - old) / wall * 100
            stats.append(ProcessStat(pid: pid, name: procs.names[pid] ?? "?", cpu: pct, memoryBytes: procs.memory[pid] ?? 0))
        }
        let top = Self.top(stats, limit: processLimit)

        let (used, totalMem) = Self.readMemory()
        return SystemSnapshot(totalLoad: total, coreLoads: loads, memoryUsed: used, memoryTotal: totalMem,
                              pressure: Self.readPressure(), processes: top)
    }

    /// Plus gourmands d'abord (CPU, puis mémoire), seuls les `limit` premiers sont gardés.
    static func top(_ stats: [ProcessStat], limit: Int) -> [ProcessStat] {
        stats.sorted { $0.cpu != $1.cpu ? $0.cpu > $1.cpu : $0.memoryBytes > $1.memoryBytes }.prefix(limit).map { $0 }
    }

    // MARK: Lecture

    private static func sum(_ ticks: [CPUTicks]) -> CPUTicks {
        CPUTicks(busy: ticks.reduce(0) { $0 + $1.busy }, idle: ticks.reduce(0) { $0 + $1.idle })
    }

    static func readCoreTicks() -> [CPUTicks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        let stride = Int(CPU_STATE_MAX)
        return (0..<Int(cpuCount)).map { cpu in
            let b = cpu * stride
            func v(_ s: Int32) -> UInt64 { UInt64(UInt32(bitPattern: info[b + Int(s)])) }
            return CPUTicks(busy: v(CPU_STATE_USER) + v(CPU_STATE_SYSTEM) + v(CPU_STATE_NICE), idle: v(CPU_STATE_IDLE))
        }
    }

    /// Mémoire utilisée comme dans le Moniteur d'activité : app (interne moins purgeable) + câblée + compressée.
    static func readMemory() -> (used: UInt64, total: UInt64) {
        let total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total) }
        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count) &- UInt64(stats.purgeable_count)
        let pages = min(app &+ UInt64(stats.wire_count) &+ UInt64(stats.compressor_page_count), total / page)
        return (pages * page, total)
    }

    static func readPressure() -> MemoryPressure {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        return MemoryPressure(level: Int(level))
    }

    private func readProcessTimes() -> (times: [Int32: UInt64], names: [Int32: String], memory: [Int32: UInt64]) {
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard bytes > 0 else { return ([:], [:], [:]) }
        var pids = [pid_t](repeating: 0, count: Int(bytes) / MemoryLayout<pid_t>.size + 16)
        let got = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        let n = Int(got) / MemoryLayout<pid_t>.size
        var times: [Int32: UInt64] = [:], names: [Int32: String] = [:], memory: [Int32: UInt64] = [:]
        var nameBuf = [CChar](repeating: 0, count: 256)
        for pid in pids.prefix(n) where pid > 0 {
            var info = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { continue }
            let ticks = info.pti_total_user &+ info.pti_total_system
            times[pid] = ticks &* UInt64(timebase.numer) / UInt64(max(1, timebase.denom))
            memory[pid] = info.pti_resident_size
            if proc_name(pid, &nameBuf, UInt32(nameBuf.count)) > 0 { names[pid] = String(cString: nameBuf) }
        }
        return (times, names, memory)
    }
}

/// Modèle observable de l'onglet Chat : ne lit rien tant que `start()` n'a pas été appelé.
@MainActor
public final class SystemMonitorModel: ObservableObject {
    @Published public private(set) var snapshot: SystemSnapshot?

    private let monitor = SystemMonitor()
    private let queue = DispatchQueue(label: "notchy.system-monitor", qos: .utility)
    private var timer: Timer?
    public let interval: TimeInterval

    public var isRunning: Bool { timer != nil }

    public init(interval: TimeInterval = 1.5) { self.interval = interval }

    public func start() {
        guard timer == nil else { return }
        queue.async { [monitor] in monitor.reset() }
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        t.tolerance = interval * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        snapshot = nil
    }

    private func poll() {
        queue.async { [monitor, weak self] in
            guard let snap = monitor.sample() else { return }
            DispatchQueue.main.async { if self?.timer != nil { self?.snapshot = snap } }
        }
    }
}
