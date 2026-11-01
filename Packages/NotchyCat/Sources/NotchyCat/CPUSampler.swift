import Darwin

/// Compteurs de ticks CPU cumulés (tous les cœurs additionnés).
public struct CPUTicks: Equatable {
    public var busy: UInt64
    public var idle: UInt64

    public init(busy: UInt64, idle: UInt64) {
        self.busy = busy
        self.idle = idle
    }

    /// Charge globale 0...1 entre deux relevés. nil si aucun tick ne s'est écoulé.
    public static func load(from old: CPUTicks, to new: CPUTicks) -> Double? {
        guard new.busy >= old.busy, new.idle >= old.idle else { return nil }
        let busy = new.busy - old.busy
        let total = busy + (new.idle - old.idle)
        guard total > 0 else { return nil }
        return min(1, max(0, Double(busy) / Double(total)))
    }
}

/// Lit la charge CPU globale via host_processor_info. Un appel coûte quelques microsecondes.
/// Non thread-safe : à utiliser depuis un seul contexte.
public final class CPUSampler {
    private var previous: CPUTicks?

    public init() {}

    /// Charge moyenne depuis le relevé précédent. nil au premier appel (pas de base de comparaison).
    public func sample() -> Double? {
        guard let now = Self.readTicks() else { return nil }
        defer { previous = now }
        guard let previous else { return nil }
        return CPUTicks.load(from: previous, to: now)
    }

    /// Repart d'une base neuve, utile après une pause pour ne pas moyenner sur le trou.
    public func reset() {
        previous = Self.readTicks()
    }

    static func readTicks() -> CPUTicks? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_,
                          vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        var busy: UInt64 = 0
        var idle: UInt64 = 0
        let stride = Int(CPU_STATE_MAX)
        for cpu in 0..<Int(cpuCount) {
            let base = cpu * stride
            busy += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            busy += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            busy += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            idle += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
        }
        return CPUTicks(busy: busy, idle: idle)
    }
}
