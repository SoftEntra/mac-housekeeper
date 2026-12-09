import Foundation
import Darwin
import IOKit
import IOKit.ps

/// Point-in-time system metrics (docs/features/09-menu-bar-monitor.md).
public struct SystemSnapshot: Sendable {
    public struct ProcessUsage: Identifiable, Sendable, Hashable {
        public var id: Int32 { pid }
        public let pid: Int32
        public let name: String
        public let cpuPercent: Double
        public let memoryBytes: UInt64
    }
    public enum MemoryPressure: String, Sendable { case normal = "Normal", warning = "Warning", critical = "Critical" }

    public var cpuTotal: Double = 0
    public var cpuPerCore: [Double] = []
    public var memoryTotal: UInt64 = 0
    public var memoryUsed: UInt64 = 0
    public var memoryCompressed: UInt64 = 0
    public var memoryPressure: MemoryPressure = .normal
    public var swapUsed: UInt64 = 0
    public var diskTotal: Int64 = 0
    public var diskAvailable: Int64 = 0
    public var diskPurgeable: Int64 = 0
    public var networkInPerSecond: Double = 0
    public var networkOutPerSecond: Double = 0
    public var topCPU: [ProcessUsage] = []
    public var topMemory: [ProcessUsage] = []
    public var battery: BatteryInfo?
    public var uptime: TimeInterval = 0

    public init() {}
}

public struct BatteryInfo: Sendable, Hashable {
    public var chargePercent: Int
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var cycleCount: Int?
    public var healthPercent: Int?
    public var condition: String?
    public var temperatureCelsius: Double?
    public var minutesRemaining: Int?
}

/// Samples system metrics. Rates (CPU, network) are computed from deltas between `sample()` calls.
public actor SystemMonitor {
    public static let shared = SystemMonitor()

    private var previousCPU: [processor_cpu_load_info] = []
    private var previousNet: (inBytes: UInt64, outBytes: UInt64, time: Date)?
    private var previousProcCPU: [Int32: (UInt64, Date)] = [:]
    /// Process names keyed by pid + start time (resolving paths is the most expensive part of a sample).
    private var nameCache: [String: String] = [:]
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t(); mach_timebase_info(&info); return info
    }()

    public init() {}

    public func sample(includeProcesses: Bool = true) -> SystemSnapshot {
        var s = SystemSnapshot()
        (s.cpuTotal, s.cpuPerCore) = cpuLoad()
        memory(&s)
        if let v = VolumeInfo.startup {
            s.diskTotal = v.total; s.diskAvailable = v.available; s.diskPurgeable = v.purgeable
        }
        (s.networkInPerSecond, s.networkOutPerSecond) = network()
        if includeProcesses { (s.topCPU, s.topMemory) = processes() }
        s.battery = cachedBattery()
        s.uptime = ProcessInfo.processInfo.systemUptime
        return s
    }

    /// Battery details change slowly, and reading them copies the battery's whole registry entry.
    private var batteryCache: (info: BatteryInfo?, date: Date)?

    private func cachedBattery() -> BatteryInfo? {
        if let cache = batteryCache, Date().timeIntervalSince(cache.date) < 20 { return cache.info }
        let info = Self.battery()
        batteryCache = (info, Date())
        return info
    }

    // MARK: CPU

    private func cpuLoad() -> (Double, [Double]) {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return (0, []) }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        var current: [processor_cpu_load_info] = []
        info.withMemoryRebound(to: processor_cpu_load_info.self, capacity: Int(count)) { ptr in
            for i in 0..<Int(count) { current.append(ptr[i]) }
        }
        defer { previousCPU = current }
        guard previousCPU.count == current.count else { return (0, Array(repeating: 0, count: current.count)) }
        var perCore: [Double] = []
        var totalUsed: Double = 0, totalAll: Double = 0
        for (now, before) in zip(current, previousCPU) {
            let user = Double(now.cpu_ticks.0 &- before.cpu_ticks.0)
            let system = Double(now.cpu_ticks.1 &- before.cpu_ticks.1)
            let idle = Double(now.cpu_ticks.2 &- before.cpu_ticks.2)
            let nice = Double(now.cpu_ticks.3 &- before.cpu_ticks.3)
            let used = user + system + nice
            let all = used + idle
            perCore.append(all > 0 ? used / all : 0)
            totalUsed += used; totalAll += all
        }
        return (totalAll > 0 ? totalUsed / totalAll : 0, perCore)
    }

    // MARK: Memory

    private func memory(_ s: inout SystemSnapshot) {
        s.memoryTotal = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        if result == KERN_SUCCESS {
            let page = UInt64(getpagesize())
            let active = UInt64(stats.active_count) * page
            let wired = UInt64(stats.wire_count) * page
            let compressed = UInt64(stats.compressor_page_count) * page
            let purgeable = UInt64(stats.purgeable_count) * page
            let external = UInt64(stats.external_page_count) * page
            // Matches Activity Monitor's "Memory Used" (app + wired + compressed).
            // Saturating: the counters are sampled non-atomically, and an unsigned underflow would crash.
            let resident = active + UInt64(stats.inactive_count) * page + UInt64(stats.speculative_count) * page
            let app = resident > purgeable + external ? resident - purgeable - external : 0
            s.memoryUsed = min(s.memoryTotal, (active > 0 ? app : 0) + wired + compressed)
            s.memoryCompressed = compressed
        }
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 {
            s.memoryPressure = level >= 4 ? .critical : (level >= 2 ? .warning : .normal)
        }
        var swap = xsw_usage()
        size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { s.swapUsed = swap.xsu_used }
    }

    // MARK: Network

    private func network() -> (Double, Double) {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return (0, 0) }
        defer { freeifaddrs(addrs) }
        var inBytes: UInt64 = 0, outBytes: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = ptr {
            let name = String(cString: ifa.pointee.ifa_name)
            if ifa.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), !name.hasPrefix("lo"),
               let data = ifa.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                inBytes += UInt64(data.pointee.ifi_ibytes)
                outBytes += UInt64(data.pointee.ifi_obytes)
            }
            ptr = ifa.pointee.ifa_next
        }
        let now = Date()
        defer { previousNet = (inBytes, outBytes, now) }
        guard let prev = previousNet else { return (0, 0) }
        let dt = now.timeIntervalSince(prev.time)
        guard dt > 0, inBytes >= prev.inBytes, outBytes >= prev.outBytes else { return (0, 0) }
        return (Double(inBytes - prev.inBytes) / dt, Double(outBytes - prev.outBytes) / dt)
    }

    // MARK: Processes

    private func processes() -> ([SystemSnapshot.ProcessUsage], [SystemSnapshot.ProcessUsage]) {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return ([], []) }
        var pids = [Int32](repeating: 0, count: Int(count) * 2)
        let actual = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        let now = Date()
        var usages: [SystemSnapshot.ProcessUsage] = []
        var newPrev: [Int32: (UInt64, Date)] = [:]
        var nameKeys: [Int32: String] = [:]
        let tb = Self.timebase
        for pid in pids.prefix(Int(actual)) where pid > 0 {
            var info = rusage_info_v4()
            let ok = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
            }
            guard ok == 0 else { continue }
            let cpuNanos = (info.ri_user_time + info.ri_system_time) * UInt64(tb.numer) / UInt64(max(tb.denom, 1))
            newPrev[pid] = (cpuNanos, now)
            var cpu = 0.0
            if let (prevNanos, prevTime) = previousProcCPU[pid], cpuNanos >= prevNanos {
                let dt = now.timeIntervalSince(prevTime)
                if dt > 0 { cpu = Double(cpuNanos - prevNanos) / 1e9 / dt * 100 }
            }
            usages.append(.init(pid: pid, name: "", cpuPercent: cpu, memoryBytes: info.ri_phys_footprint))
            nameKeys[pid] = "\(pid)-\(info.ri_proc_start_abstime)"
        }
        previousProcCPU = newPrev
        // Only the processes that are shown need a name.
        func named(_ list: [SystemSnapshot.ProcessUsage]) -> [SystemSnapshot.ProcessUsage] {
            list.map { p in
                let key = nameKeys[p.pid] ?? "\(p.pid)"
                let name = nameCache[key] ?? Self.processName(p.pid)
                nameCache[key] = name
                return .init(pid: p.pid, name: name, cpuPercent: p.cpuPercent, memoryBytes: p.memoryBytes)
            }
        }
        if nameCache.count > 2000 { nameCache.removeAll() }
        let topCPU = named(Array(usages.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(5)))
        let topMem = named(Array(usages.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(5)))
        return (topCPU, topMem)
    }

    static func processName(_ pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        if proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 {
            let path = Self.string(buffer)
            if let range = path.range(of: ".app/") {
                return URL(fileURLWithPath: String(path[..<range.lowerBound])).lastPathComponent
            }
            return URL(fileURLWithPath: path).lastPathComponent
        }
        var name = [CChar](repeating: 0, count: 256)
        proc_name(pid, &name, UInt32(name.count))
        return string(name)
    }

    static func string(_ chars: [CChar]) -> String {
        let bytes = chars.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: Battery

    public static func battery() -> BatteryInfo? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return nil }
        let current = dict["CurrentCapacity"] as? Int ?? 0
        let max = dict["MaxCapacity"] as? Int ?? 100
        let percent = max > 0 ? (max <= 100 ? current : current * 100 / max) : current
        // Capacity keys are top-level on some models and nested in "BatteryData" on others.
        let data = dict["BatteryData"] as? [String: Any] ?? [:]
        func int(_ key: String) -> Int? { dict[key] as? Int ?? data[key] as? Int }
        var health: Int?
        if let raw = int("AppleRawMaxCapacity") ?? int("FullChargeCapacity") ?? int("NominalChargeCapacity"),
           let design = int("DesignCapacity"), design > 0 {
            health = min(100, raw * 100 / design)
        }
        var condition: String?
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
           let first = list.first,
           let desc = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue() as? [String: Any] {
            condition = desc["BatteryHealth"] as? String
        }
        let time = dict["TimeRemaining"] as? Int
        return BatteryInfo(chargePercent: percent,
                           isCharging: dict["IsCharging"] as? Bool ?? false,
                           isPluggedIn: dict["ExternalConnected"] as? Bool ?? false,
                           cycleCount: dict["CycleCount"] as? Int,
                           healthPercent: health,
                           condition: condition,
                           temperatureCelsius: (dict["Temperature"] as? Int).map { Double($0) / 100 },
                           minutesRemaining: (time ?? 0) > 0 && (time ?? 0) < 65535 ? time : nil)
    }
}
